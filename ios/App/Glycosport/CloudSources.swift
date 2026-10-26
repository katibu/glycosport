import CryptoKit
import Foundation
import Security

/// The glucose sources the user can pick. CareLink Connect signs in on Medtronic's page; LibreLinkUp
/// and Dexcom Share are the CGM makers' follower clouds, unofficial and kept as small as possible:
/// they can stop working whenever the maker changes them, and then fail with a clear message.
enum SourceKind: String, CaseIterable, Identifiable {
    case careLink, libreLinkUp, dexcomShare
    static let key = "glucose.source"

    var id: Self { self }
    var title: String {
        switch self {
        case .careLink: "CareLink"
        case .libreLinkUp: "LibreLinkUp"
        case .dexcomShare: "Dexcom Share"
        }
    }

    static var selected: SourceKind {
        UserDefaults.standard.string(forKey: key).flatMap(SourceKind.init) ?? .careLink
    }
}

extension CareLinkMetrics {
    /// A sensor-only source knows nothing about the pump.
    static let none = CareLinkMetrics(
        activeInsulin: nil, temporaryTargetMinutes: nil, timeInRange: nil, aboveRange: nil, belowRange: nil,
        averageGlucose: nil, reservoirUnits: nil, pumpBatteryLevel: nil, sensorState: nil, sensorBatteryLevel: nil,
        sensorRemainingMinutes: nil, nextCalibrationMinutes: nil, sensorCalibrationFree: nil, sensorInRange: nil,
        lastMedicalDeviceUpdate: nil, lastConduitUpdate: nil, pumpCommunicationState: nil, conduitInRange: nil,
        medicalDeviceInRange: nil
    )
}

/// The account of a follower cloud, with what the last sign-in returned, in the Keychain of this
/// device only. Keeping the ticket avoids a new login on every background wake (LibreLinkUp locks
/// accounts that log in too often).
struct CloudAccount: Codable, Equatable {
    var username: String
    var password: String
    var region: String
    var host: String?
    var token: String?
    var expires: Date?
    var accountID: String?
    var patientID: String?
}

struct CloudAccountStore {
    let service: String

    func read() -> CloudAccount? {
        var result: CFTypeRef?
        guard SecItemCopyMatching(query(returning: true) as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(CloudAccount.self, from: data)
    }

    func save(_ account: CloudAccount) {
        guard let data = try? JSONEncoder().encode(account) else { return }
        let identity = query(returning: false)
        if SecItemUpdate(identity as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            var add = identity
            add[kSecValueData as String] = data
            // Readable after the first unlock: the watch wakes the app in the background.
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    func delete() { SecItemDelete(query(returning: false) as CFDictionary) }

    private func query(returning: Bool) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "account"
        ]
        if returning {
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
        }
        return q
    }
}

/// What both follower clouds share: the stored account, the status, sign-in and the way back off.
@MainActor
class CloudSource: ObservableObject {
    @Published private(set) var status: ConnectionStatus = .disconnected
    @Published private(set) var lastError: String?
    var account: CloudAccount? {
        didSet { if let account { store.save(account) } else { store.delete() } }
    }
    private let store: CloudAccountStore
    /// After a 429 the cloud is left alone until this time.
    private var blockedUntil: Date?

    init(service: String) {
        store = CloudAccountStore(service: service)
        account = store.read()
        status = account == nil ? .disconnected : .connected
    }

    func restore() async { status = account == nil ? .disconnected : .connected }

    /// Checks the account by reading once; only an account that works is kept.
    func signIn(username: String, password: String, region: String) async -> Bool {
        status = .verifying
        let previous = account
        account = CloudAccount(username: username.trimmingCharacters(in: .whitespaces), password: password, region: region)
        do {
            _ = try await latestSnapshot()
            lastError = nil
            return true
        } catch {
            account = previous
            status = previous == nil ? .disconnected : .connected
            lastError = Self.message(for: error)
            return false
        }
    }

    func disconnect() {
        account = nil
        status = .disconnected
        lastError = nil
    }

    func latestSnapshot() async throws -> GlucoseSnapshot {
        guard var current = account else {
            status = .disconnected
            throw GlucoseSourceError.authenticationRequired
        }
        if let blockedUntil, blockedUntil > Date() { throw GlucoseSourceError.unavailable }
        do {
            let snapshot = try await fetch(&current)
            account = current
            status = .connected
            lastError = nil
            return snapshot
        } catch GlucoseSourceError.authenticationRequired {
            // The ticket expired or was refused: sign in again once with the stored password.
            current.token = nil
            do {
                let snapshot = try await fetch(&current)
                account = current
                status = .connected
                return snapshot
            } catch GlucoseSourceError.authenticationRequired {
                status = .sessionExpired
                throw GlucoseSourceError.authenticationRequired
            }
        }
    }

    func glucoseHistory(from start: Date, to end: Date) async throws -> [GlucoseSample] {
        try await latestSnapshot().history.filter { $0.timestamp >= start && $0.timestamp <= end }
    }

    /// One read with the account's ticket, signing in first when there is none. Updates the account.
    func fetch(_ account: inout CloudAccount) async throws -> GlucoseSnapshot { fatalError("subclass") }

    func send(_ request: URLRequest) async throws -> Data {
        var request = request
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GlucoseSourceError.unavailable }
        switch http.statusCode {
        case 200..<300: return data
        case 401, 403: throw GlucoseSourceError.authenticationRequired
        case 429:
            let wait = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 15 * 60
            blockedUntil = Date().addingTimeInterval(wait)
            throw GlucoseSourceError.unavailable
        default: throw GlucoseSourceError.http(http.statusCode)
        }
    }

    static func message(for error: Error) -> String {
        switch error as? GlucoseSourceError {
        case .authenticationRequired:
            L10n.t("Usuari o contrasenya incorrectes.", "Usuario o contraseña incorrectos.", "Wrong username or password.")
        case .invalidReading(let detail):
            detail
        case .noSensorReading:
            L10n.t("El compte funciona, però encara no hi ha cap lectura del sensor.", "La cuenta funciona, pero todavía no hay ninguna lectura del sensor.", "The account works, but there is no sensor reading yet.")
        case .unavailable:
            L10n.t("El servei no respon o ha limitat les consultes. Torna-ho a provar d’aquí a uns minuts.", "El servicio no responde o ha limitado las consultas. Vuelve a intentarlo dentro de unos minutos.", "The service is not answering or has limited requests. Try again in a few minutes.")
        default:
            L10n.t("No s’ha pogut connectar.", "No se ha podido conectar.", "Could not connect.")
        }
    }
}

// MARK: - LibreLinkUp

/// FreeStyle Libre 2/3 through LibreLinkUp, with the follower account the patient invited.
/// Requests follow the open clients that work today (nightscout-librelink-up): app product and
/// version headers, and the SHA-256 of the user id as Account-Id.
final class LibreLinkUpSource: CloudSource, GlucoseSource {
    /// shortcut: the app version Abbott expects changes now and then; raise it when sign-in starts failing with 403.
    static let appVersion = "4.16.0"

    init() { super.init(service: "com.katibu.glycosport.librelinkup") }

    override func fetch(_ account: inout CloudAccount) async throws -> GlucoseSnapshot {
        if account.token == nil || (account.expires ?? .distantPast) < Date() { try await login(&account) }
        if account.patientID == nil {
            let data = try await send(request(account, path: "/llu/connections"))
            guard let patient = LibreLinkUpParser.firstPatientID(data) else {
                throw GlucoseSourceError.invalidReading(L10n.t(
                    "Aquest compte de LibreLinkUp no segueix cap persona. Accepta la invitació a l’app LibreLinkUp.",
                    "Esta cuenta de LibreLinkUp no sigue a nadie. Acepta la invitación en la app LibreLinkUp.",
                    "This LibreLinkUp account follows no one. Accept the invitation in the LibreLinkUp app."))
            }
            account.patientID = patient
        }
        let data = try await send(request(account, path: "/llu/connections/\(account.patientID!)/graph"))
        return try LibreLinkUpParser.snapshot(data, now: Date())
    }

    private func login(_ account: inout CloudAccount) async throws {
        var host = account.host ?? "api-\(account.region).libreview.io"
        for _ in 0..<2 {   // the first answer can be a redirect to the account's region
            var login = request(account, host: host, path: "/llu/auth/login", authorized: false)
            login.httpMethod = "POST"
            login.httpBody = try JSONSerialization.data(withJSONObject: ["email": account.username, "password": account.password])
            switch try LibreLinkUpParser.login(try await send(login)) {
            case .redirect(let region):
                host = "api-\(region).libreview.io"
            case .ticket(let token, let expires, let userID):
                account.host = host
                account.token = token
                account.expires = expires
                account.accountID = LibreLinkUpParser.accountID(userID)
                return
            }
        }
        throw GlucoseSourceError.unavailable
    }

    private func request(_ account: CloudAccount, host: String? = nil, path: String, authorized: Bool = true) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://\(host ?? account.host ?? "api-eu.libreview.io")\(path)")!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue("llu.ios", forHTTPHeaderField: "product")
        request.setValue(Self.appVersion, forHTTPHeaderField: "version")
        if authorized, let token = account.token, let id = account.accountID {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue(id, forHTTPHeaderField: "Account-Id")
        }
        return request
    }
}

enum LibreLinkUpParser {
    enum Login: Equatable { case redirect(String), ticket(String, Date, String) }

    static func login(_ data: Data) throws -> Login {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw GlucoseSourceError.invalidResponse }
        let status = (root["status"] as? NSNumber)?.intValue ?? -1
        let body = root["data"] as? [String: Any]
        if body?["redirect"] as? Bool == true, let region = body?["region"] as? String, !region.isEmpty {
            return .redirect(region.lowercased())
        }
        if status == 4 {   // terms or privacy notice waiting in the LibreLinkUp app
            throw GlucoseSourceError.invalidReading(L10n.t(
                "Obre l’app LibreLinkUp i accepta les condicions que t’hi demana; després torna-ho a provar.",
                "Abre la app LibreLinkUp y acepta las condiciones que te pide; después vuelve a intentarlo.",
                "Open the LibreLinkUp app and accept the terms it asks for, then try again."))
        }
        guard status == 0,
              let ticket = body?["authTicket"] as? [String: Any],
              let token = ticket["token"] as? String,
              let expires = (ticket["expires"] as? NSNumber)?.doubleValue,
              let userID = (body?["user"] as? [String: Any])?["id"] as? String else {
            throw GlucoseSourceError.authenticationRequired
        }
        return .ticket(token, Date(timeIntervalSince1970: expires), userID)
    }

    static func accountID(_ userID: String) -> String {
        SHA256.hash(data: Data(userID.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func firstPatientID(_ data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["data"] as? [[String: Any]] else { return nil }
        return list.first?["patientId"] as? String
    }

    /// The graph: the current measurement plus about 12 h of history, times in UTC ("FactoryTimestamp").
    static func snapshot(_ data: Data, now: Date) throws -> GlucoseSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = root["data"] as? [String: Any] else { throw GlucoseSourceError.invalidResponse }
        let history = ((body["graphData"] as? [[String: Any]]) ?? []).compactMap(sample)
        guard let current = (body["connection"] as? [String: Any])?["glucoseMeasurement"] as? [String: Any],
              let latest = sample(current) else { throw GlucoseSourceError.noSensorReading }
        let trend: GlucoseReading.Trend = switch (current["TrendArrow"] as? NSNumber)?.intValue {
        case 1: .down
        case 2: .downRight
        case 3: .flat
        case 4: .upRight
        case 5: .up
        default: .unknown
        }
        return GlucoseSnapshot(
            reading: try sensorReading(latest, trend: trend, now: now),
            history: (history + [latest]).sorted { $0.timestamp < $1.timestamp },
            metrics: .none
        )
    }

    private static let utc: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "M/d/yyyy h:mm:ss a"
        return formatter
    }()

    private static func sample(_ item: [String: Any]) -> GlucoseSample? {
        guard let value = (item["ValueInMgPerDl"] as? NSNumber)?.doubleValue, value > 0,
              let stamp = item["FactoryTimestamp"] as? String,
              let date = utc.date(from: stamp) else { return nil }
        return GlucoseSample(timestamp: date, glucose: Int(value.rounded()))
    }
}

// MARK: - Dexcom Share

/// Dexcom G6/G7/ONE+ through Dexcom Share, with the patient's own account (not a follower's).
/// Share only answers while the patient has at least one follower set up in the Dexcom app.
final class DexcomShareSource: CloudSource, GlucoseSource {
    static let regions = ["ous", "us", "jp"]
    private static let noSession = "00000000-0000-0000-0000-000000000000"

    init() { super.init(service: "com.katibu.glycosport.dexcomshare") }

    override func fetch(_ account: inout CloudAccount) async throws -> GlucoseSnapshot {
        let base = switch account.region {
        case "us": "https://share2.dexcom.com/ShareWebServices/Services/"
        case "jp": "https://share.dexcom.jp/ShareWebServices/Services/"
        default: "https://shareous1.dexcom.com/ShareWebServices/Services/"
        }
        let application = account.region == "jp" ? "d8665ade-9673-4e27-9ff6-92db4ce13d13" : "d89443d2-327c-4a6f-89e5-496bbb0317db"
        if account.token == nil {
            let accountID = try await post(base + "General/AuthenticatePublisherAccount",
                                           ["accountName": account.username, "password": account.password, "applicationId": application])
            let session = try await post(base + "General/LoginPublisherAccountById",
                                         ["accountId": accountID, "password": account.password, "applicationId": application])
            guard session != Self.noSession else { throw GlucoseSourceError.authenticationRequired }
            account.token = session
        }
        var read = URLRequest(url: URL(string: base + "Publisher/ReadPublisherLatestGlucoseValues?sessionId=\(account.token!)&minutes=1440&maxCount=288")!)
        read.httpMethod = "POST"
        read.setValue("application/json", forHTTPHeaderField: "Accept")
        return try DexcomShareParser.snapshot(try await sendShare(read), now: Date())
    }

    /// Share answers errors with a 500 and a JSON code; a dead session must lead to a new sign-in.
    private func sendShare(_ request: URLRequest) async throws -> Data {
        do {
            return try await send(request)
        } catch GlucoseSourceError.http(500) {
            throw GlucoseSourceError.authenticationRequired
        }
    }

    private func post(_ url: String, _ body: [String: String]) async throws -> String {
        var request = URLRequest(url: URL(string: url)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await sendShare(request)
        guard let value = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? String else {
            throw GlucoseSourceError.invalidResponse
        }
        return value
    }
}

enum DexcomShareParser {
    /// Newest first; "WT" is "Date(1761470100000)", milliseconds since 1970 (UTC).
    static func snapshot(_ data: Data, now: Date) throws -> GlucoseSnapshot {
        guard let list = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw GlucoseSourceError.invalidResponse }
        let readings: [(GlucoseSample, Any?)] = list.compactMap { item in
            guard let value = (item["Value"] as? NSNumber)?.intValue, value > 0,
                  let stamp = (item["WT"] as? String) ?? (item["DT"] as? String),
                  let date = date(stamp) else { return nil }
            return (GlucoseSample(timestamp: date, glucose: value), item["Trend"])
        }
        guard let latest = readings.max(by: { $0.0.timestamp < $1.0.timestamp }) else { throw GlucoseSourceError.noSensorReading }
        return GlucoseSnapshot(
            reading: try sensorReading(latest.0, trend: trend(latest.1), now: now),
            history: readings.map(\.0).sorted { $0.timestamp < $1.timestamp },
            metrics: .none
        )
    }

    static func date(_ stamp: String) -> Date? {
        guard let start = stamp.firstIndex(of: "("),
              let millis = Double(stamp[stamp.index(after: start)...].prefix { $0.isNumber }) else { return nil }
        return Date(timeIntervalSince1970: millis / 1000)
    }

    /// Older accounts send the trend as a number, newer ones as a name.
    private static func trend(_ value: Any?) -> GlucoseReading.Trend {
        let names = ["None", "DoubleUp", "SingleUp", "FortyFiveUp", "Flat", "FortyFiveDown", "SingleDown", "DoubleDown"]
        let name = (value as? String) ?? (value as? NSNumber).flatMap { names.indices.contains($0.intValue) ? names[$0.intValue] : nil }
        return switch name {
        case "DoubleUp": .doubleUp
        case "SingleUp": .up
        case "FortyFiveUp": .upRight
        case "Flat": .flat
        case "FortyFiveDown": .downRight
        case "SingleDown": .down
        case "DoubleDown": .doubleDown
        default: .unknown
        }
    }
}

/// The sensor's own time is the reading's time. A reading from the future (a wrong clock or time
/// zone) is refused rather than shown as fresh, as CareLink's are.
private func sensorReading(_ sample: GlucoseSample, trend: GlucoseReading.Trend, now: Date) throws -> GlucoseReading {
    guard sample.timestamp <= now.addingTimeInterval(FreshnessPolicy.clockSkewTolerance) else {
        throw GlucoseSourceError.invalidReading("horaLecturaFutura: \(Int(sample.timestamp.timeIntervalSince(now)))s")
    }
    let safeDate = min(sample.timestamp, now)
    return try GlucoseReading(
        glucose: sample.glucose,
        unit: .mgdl,
        trend: trend,
        sourceTimestamp: safeDate,
        receivedTimestamp: now,
        status: FreshnessPolicy.standard.classify(sourceTimestamp: safeDate, now: now) == .recent ? .ok : .delayed
    )
}
