import Foundation

struct GlucoseSample: Equatable, Sendable {
    let timestamp: Date
    let glucose: Int
}

struct CareLinkSnapshot: Sendable {
    let reading: GlucoseReading
    let history: [GlucoseSample]
    let metrics: CareLinkMetrics
    let availableFieldPaths: [String]
}

struct CareLinkMetrics: Equatable, Sendable {
    let activeInsulin: Double?
    let temporaryTargetMinutes: Int?
    let timeInRange: Double?
    let averageGlucose: Double?
    let sensorState: String?
    let sensorBatteryLevel: Double?
    let sensorRemainingMinutes: Int?
    let nextCalibrationMinutes: Int?
    let sensorInRange: Bool?
}

struct CareLinkRefreshResult: Sendable {
    let credential: CareLinkCredential
    let statusCode: Int
    let tokenRotated: Bool
    let responseCookies: [CareLinkCookieMetadata]
    let method: String
}

struct CareLinkAPI {
    let credential: CareLinkCredential

    func latestReading(now: Date = Date()) async throws -> GlucoseReading {
        try await latestSnapshot(now: now).reading
    }

    func latestSnapshot(now: Date = Date()) async throws -> CareLinkSnapshot {
        async let profileRequest = request(path: "/patient/users/me/profile")
        async let userRequest = request(path: "/patient/users/me")
        async let settingsRequest = request(path: "/patient/countries/es/settings?language=es")
        let (profileData, userData, settingsData) = try await (profileRequest, userRequest, settingsRequest)
        let profile = try JSONDecoder().decode(Profile.self, from: profileData)
        guard let user = try JSONSerialization.jsonObject(with: userData) as? [String: Any],
              let rawRole = user["role"] as? String,
              let patientID = identifier(user["id"]),
              let settings = try JSONSerialization.jsonObject(with: settingsData) as? [String: Any],
              let endpointString = settings["blePereodicDataEndpoint"] as? String,
              let endpoint = URL(string: endpointString),
              endpoint.scheme == "https",
              endpoint.host?.hasSuffix("minimed.eu") == true else {
            throw CareLinkAPIError.invalidResponse("bootstrap_response")
        }
        let role = rawRole.uppercased().contains("CARE_PARTNER") ? "carepartner" : "patient"
        let body = ["patientId": patientID, "username": profile.username, "role": role]
        var data: Data?
        var lastData: Data?
        var reading: GlucoseReading?
        for attempt in 0..<3 {
            let candidate = try await request(url: endpoint, method: "POST", body: body)
            lastData = candidate
            if let parsed = try? CareLinkReadingParser.parse(candidate, receivedAt: now) {
                data = candidate
                reading = parsed
                break
            }
            if attempt < 2 { try await Task.sleep(for: .seconds(2)) }
        }
        guard let data, let reading else {
            let fields = lastData.map(CareLinkReadingParser.safeFieldPaths) ?? []
            let summary = fields.prefix(16).joined(separator: ",")
            throw CareLinkAPIError.invalidResponse(summary.isEmpty ? "empty_or_unknown_payload" : "fields:\(summary)")
        }
        return CareLinkSnapshot(
            reading: reading,
            history: CareLinkReadingParser.history(data, now: now),
            metrics: CareLinkReadingParser.metrics(data),
            availableFieldPaths: CareLinkReadingParser.safeFieldPaths(data)
        )
    }

    static func reauthenticate(credential: CareLinkCredential) async throws -> CareLinkRefreshResult {
        do {
            return try await directReauthenticate(credential: credential)
        } catch CareLinkAPIError.authenticationRequired {
            return try await ssoReauthenticate(credential: credential)
        }
    }

    private static func directReauthenticate(credential: CareLinkCredential) async throws -> CareLinkRefreshResult {
        let url = URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(credential.cookieHeader(for: url), forHTTPHeaderField: "Cookie")
        request.setValue("https://carelink.minimed.eu/app/home", forHTTPHeaderField: "Referer")
        request.httpBody = Data()

        let (data, response) = try await perform(request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 { throw CareLinkAPIError.authenticationRequired }
        guard (200..<300).contains(http.statusCode) else { throw CareLinkAPIError.http(http.statusCode) }

        let headerFields = http.allHeaderFields.reduce(into: [String: String]()) { fields, item in
            fields[String(describing: item.key)] = String(describing: item.value)
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headerFields, for: url)
        let storedCookies = cookies.map(CareLinkCookie.init)
        var refreshedToken = cookies.first(where: { $0.name == "auth_tmp_token" })?.value
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["auth_tmp_token", "access_token", "token"] {
                if let refreshed = object[key] as? String, !refreshed.isEmpty {
                    refreshedToken = refreshed
                    break
                }
            }
        }
        let refreshed = credential.merging(token: refreshedToken, cookies: storedCookies)
        return CareLinkRefreshResult(
            credential: refreshed,
            statusCode: http.statusCode,
            tokenRotated: refreshed.token != credential.token,
            responseCookies: cookies.map(CareLinkCookieMetadata.init),
            method: "direct"
        )
    }

    private static func ssoReauthenticate(credential: CareLinkCredential) async throws -> CareLinkRefreshResult {
        let loginURL = URL(string: "https://carelink.minimed.eu/patient/sso/login?country=es&lang=es")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        guard let cookieStorage = configuration.httpCookieStorage else {
            throw CareLinkAPIError.unavailable
        }
        for cookie in credential.cookies.compactMap(\.httpCookie)
        where cookie.expiresDate.map({ $0 > Date() }) ?? true {
            cookieStorage.setCookie(cookie)
        }

        var request = URLRequest(url: loginURL)
        request.timeoutInterval = 30
        request.setValue("text/html,application/xhtml+xml,application/json", forHTTPHeaderField: "Accept")
        let session = URLSession(configuration: configuration)
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        guard (200..<400).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 { throw CareLinkAPIError.authenticationRequired }
            throw CareLinkAPIError.http(http.statusCode)
        }

        let cookies = cookieStorage.cookies?.filter { $0.domain.lowercased().hasSuffix("minimed.eu") } ?? []
        guard let refreshedToken = cookies.first(where: {
            $0.name == "auth_tmp_token" && !$0.value.isEmpty && $0.value != credential.token
        })?.value else {
            throw CareLinkAPIError.authenticationRequired
        }
        let refreshed = credential.merging(token: refreshedToken, cookies: cookies.map(CareLinkCookie.init))
        return CareLinkRefreshResult(
            credential: refreshed,
            statusCode: http.statusCode,
            tokenRotated: true,
            responseCookies: cookies.map(CareLinkCookieMetadata.init),
            method: "sso"
        )
    }

    private func identifier(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private func request(path: String) async throws -> Data {
        let url = URL(string: "https://carelink.minimed.eu\(path)")!
        return try await request(url: url, method: "GET", body: Optional<[String: String]>.none)
    }

    private func request<Body: Encodable>(url: URL, method: String, body: Body?) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue(credential.cookieHeader(for: url), forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await Self.perform(request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 { throw CareLinkAPIError.authenticationRequired }
        guard (200..<300).contains(http.statusCode) else { throw CareLinkAPIError.http(http.statusCode) }
        return data
    }

    private static func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        var lastError: Error?
        for attempt in 0..<3 {
            do {
                return try await URLSession.shared.data(for: request)
            } catch {
                if error is CancellationError { throw error }
                lastError = error
                if attempt < 2 {
                    try await Task.sleep(for: .milliseconds(400 * (attempt + 1)))
                }
            }
        }
        throw lastError ?? CareLinkAPIError.unavailable
    }

    private struct Profile: Decodable { let username: String }
}

enum CareLinkAPIError: Error, Equatable {
    case authenticationRequired, unavailable
    case invalidResponse(String? = nil)
    case http(Int)
}

enum CareLinkReadingParser {
    static func parse(_ data: Data, receivedAt: Date) throws -> GlucoseReading {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let glucose = glucoseValue(in: root), glucose > 0,
              let sourceDate = sourceDate(in: root) else { throw CareLinkAPIError.invalidResponse() }
        let safeDate = min(sourceDate, receivedAt)
        return try GlucoseReading(
            glucose: glucose,
            unit: unit(in: root),
            trend: trend(in: root),
            sourceTimestamp: safeDate,
            receivedTimestamp: receivedAt,
            status: receivedAt.timeIntervalSince(safeDate) > 600 ? .delayed : .ok
        )
    }

    static func history(_ data: Data, now: Date, limit: Int = 12) -> [GlucoseSample] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let values = root["sgs"] as? [[String: Any]] else { return [] }
        let oldest = now.addingTimeInterval(-60 * 60)
        return values.compactMap { item -> GlucoseSample? in
            guard let value = number(item["sg"]), value > 0,
                  let timestamp = date(item["datetime"]),
                  timestamp >= oldest,
                  timestamp <= now.addingTimeInterval(60) else { return nil }
            return GlucoseSample(timestamp: timestamp, glucose: Int(value.rounded()))
        }
        .sorted { $0.timestamp < $1.timestamp }
        .suffix(limit)
    }

    static func safeFieldPaths(_ data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var paths = Set<String>()
        collectFieldPaths(in: root, path: "", depth: 0, into: &paths)
        return paths.sorted()
    }

    static func metrics(_ data: Data) -> CareLinkMetrics {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return CareLinkMetrics(
                activeInsulin: nil, temporaryTargetMinutes: nil, timeInRange: nil,
                averageGlucose: nil, sensorState: nil, sensorBatteryLevel: nil,
                sensorRemainingMinutes: nil, nextCalibrationMinutes: nil, sensorInRange: nil
            )
        }
        let activeInsulin = (root["activeInsulin"] as? [String: Any]).flatMap { number($0["amount"]) }
        let durationHours = number(root["sensorDurationHours"]).map(Int.init) ?? 0
        let durationMinutes = number(root["sensorDurationMinutes"]).map(Int.init) ?? 0
        let rawSensorDuration = durationHours * 60 + durationMinutes
        let sensorDuration = rawSensorDuration > 0 && rawSensorDuration <= 10_080 ? rawSensorDuration : nil
        let rawCalibration = number(root["timeToNextCalibrationMinutes"]).map(Int.init)
        let calibration = rawCalibration.flatMap { $0 >= 0 && $0 <= 1_440 ? $0 : nil }
        let rawBattery = number(root["gstBatteryLevel"])
        let battery = rawBattery.flatMap { $0 >= 0 && $0 <= 100 ? $0 : nil }
        return CareLinkMetrics(
            activeInsulin: activeInsulin,
            temporaryTargetMinutes: temporaryTargetMinutes(in: root),
            timeInRange: number(root["timeInRange"]),
            averageGlucose: number(root["averageSGFloat"]) ?? number(root["averageSG"]),
            sensorState: normalizedSensorState(root["sensorState"] as? String),
            sensorBatteryLevel: battery,
            sensorRemainingMinutes: sensorDuration,
            nextCalibrationMinutes: calibration,
            sensorInRange: bool(root["conduitSensorInRange"])
        )
    }

    private static func normalizedSensorState(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        if value.uppercased() == "ERROR_MESSAGE" { return "ERROR" }
        return value
    }

    private static func temporaryTargetMinutes(in root: [String: Any]) -> Int? {
        for key in ["tempTargetRemainingMinutes", "temporaryTargetRemainingMinutes", "tempTargetDuration", "temporaryTargetDuration"] {
            if let value = number(root[key]), value >= 0 { return Int(value) }
        }
        guard let banners = root["pumpBannerState"] as? [[String: Any]] else { return nil }
        for banner in banners {
            let description = banner.values.compactMap { $0 as? String }.joined(separator: " ").uppercased()
            guard description.contains("TEMP") && (description.contains("TARGET") || description.contains("OBJECT")) else { continue }
            for key in ["remainingDuration", "duration", "minutesRemaining", "timeRemaining"] {
                if let value = number(banner[key]), value >= 0 { return Int(value) }
            }
        }
        return nil
    }

    private static func collectFieldPaths(
        in value: Any,
        path: String,
        depth: Int,
        into paths: inout Set<String>
    ) {
        guard depth < 5 else { return }
        if let dictionary = value as? [String: Any] {
            for key in dictionary.keys.sorted() where !isSensitiveField(key) {
                let childPath = path.isEmpty ? key : "\(path).\(key)"
                paths.insert(childPath)
                if let child = dictionary[key] {
                    collectFieldPaths(in: child, path: childPath, depth: depth + 1, into: &paths)
                }
            }
        } else if let array = value as? [Any] {
            let arrayPath = path + "[]"
            paths.insert(arrayPath)
            for child in array.prefix(3) {
                collectFieldPaths(in: child, path: arrayPath, depth: depth + 1, into: &paths)
            }
        }
    }

    private static func isSensitiveField(_ key: String) -> Bool {
        let normalized = key.lowercased().replacingOccurrences(of: "_", with: "")
        let blocked = [
            "username", "firstname", "lastname", "fullname", "patientname", "devicename",
            "email", "address",
            "phone", "password", "token", "serialnumber", "patientid", "deviceid",
            "accountid", "userid", "profileid", "login"
        ]
        return normalized == "id" || normalized == "name" || blocked.contains { normalized.contains($0) }
    }

    private static func glucoseValue(in root: [String: Any]) -> Int? {
        if let last = root["lastSG"] as? [String: Any], let value = number(last["sg"]) { return Int(value.rounded()) }
        if let values = root["sgs"] as? [[String: Any]],
           let latest = values.max(by: { date($0["datetime"]) ?? .distantPast < date($1["datetime"]) ?? .distantPast }),
           let value = number(latest["sg"]) { return Int(value.rounded()) }
        return nil
    }

    private static func sourceDate(in root: [String: Any]) -> Date? {
        if let last = root["lastSG"] as? [String: Any], let value = date(last["datetime"]) { return value }
        if let value = date(root["lastSensorTS"]) { return value }
        if let values = root["sgs"] as? [[String: Any]] { return values.compactMap { date($0["datetime"]) }.max() }
        return nil
    }

    private static func unit(in root: [String: Any]) -> GlucoseReading.Unit {
        ((root["bgUnits"] as? String)?.lowercased().contains("mmol") == true) ? .mmol : .mgdl
    }

    private static func trend(in root: [String: Any]) -> GlucoseReading.Trend {
        let raw = ((root["lastSGTrend"] as? String) ?? "").uppercased()
            .replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
        return switch raw {
        case "UPFAST", "UPDOUBLE", "DOUBLEUP": .doubleUp
        case "UP": .up
        case "UPSLOW", "UPRIGHT": .upRight
        case "FLAT", "NONE", "STABLE": .flat
        case "DOWNSLOW", "DOWNRIGHT": .downRight
        case "DOWN": .down
        case "DOWNFAST", "DOWNDOUBLE", "DOUBLEDOWN": .doubleDown
        default: .unknown
        }
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String {
            return Double(string.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        if let value = value as? String {
            if value.caseInsensitiveCompare("true") == .orderedSame { return true }
            if value.caseInsensitiveCompare("false") == .orderedSame { return false }
        }
        return nil
    }

    private static func date(_ value: Any?) -> Date? {
        if let number = number(value) {
            return Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1000 : number)
        }
        guard let string = value as? String else { return nil }
        if let timestamp = Double(string.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return Date(timeIntervalSince1970: timestamp > 10_000_000_000 ? timestamp / 1000 : timestamp)
        }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }
}
