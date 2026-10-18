import Foundation
import Security
@preconcurrency import WebKit

@MainActor
final class CareLinkSession: ObservableObject {
    enum Status: Equatable {
        case disconnected, checking, authenticating, verifying, connected, sessionExpired

        var description: String {
            switch self {
            case .disconnected: L10n.t("No connectat", "No conectado", "Not connected")
            case .checking: L10n.t("Comprovant sessió", "Comprobando sesión", "Checking session")
            case .authenticating: L10n.t("Autenticant", "Autenticando", "Authenticating")
            case .verifying: L10n.t("Verificant", "Verificando", "Verifying")
            case .connected: L10n.t("Connectat", "Conectado", "Connected")
            case .sessionExpired: L10n.t("Sessió caducada", "Sesión caducada", "Session expired")
            }
        }
    }

    @Published private(set) var status: Status = .disconnected
    /// CareLink Connect refusals in a row; a third one means the access is really gone.
    private var connectRefusals = 0
    #if DEBUG
    /// Simulator screenshots only.
    func demoConnect() { status = .connected }
    #endif
    @Published private(set) var lastError: String?
    @Published var showsLogin = false
    @Published private(set) var hasSavedLogin: Bool
    /// True when CareLink Connect (OAuth with refresh token) is the active
    /// connection. The patient web session remains as a fallback and is the
    /// only source of the 30-day Dashboard history.
    @Published private(set) var usesConnect: Bool
    /// Which sign-in to offer when a new login is required.
    @Published private(set) var prefersConnect: Bool

    private let authentication = CareLinkPatientAuthentication()
    private let savedLoginStore = CareLinkSavedLoginStore()
    private let connect = CareLinkConnectClient()
    private static let prefersConnectKey = "carelink.connection.prefersConnect"

    init() {
        hasSavedLogin = savedLoginStore.exists
        usesConnect = connect.hasCredential
        prefersConnect = UserDefaults.standard.bool(forKey: Self.prefersConnectKey)
        if usesConnect {
            // A refresh token needs no network check to be usable.
            status = .connected
        } else if authentication.hasStoredToken {
            status = .checking
        }
    }

    var supportsDashboardHistory: Bool { authentication.hasStoredToken }

    func completeConnectSignIn(
        code: String,
        pkce: CareLinkPKCE,
        configuration: CareLinkConnectConfiguration
    ) async -> Bool {
        status = .verifying
        do {
            try await connect.signIn(code: code, pkce: pkce, configuration: configuration)
            usesConnect = true
            prefersConnect = true
            UserDefaults.standard.set(true, forKey: Self.prefersConnectKey)
            status = .connected
            lastError = nil
            showsLogin = false
            return true
        } catch {
            status = authentication.hasStoredToken ? .connected : .disconnected
            lastError = L10n.t(
                "CareLink Connect no ha acceptat aquest compte.",
                "CareLink Connect no ha aceptado esta cuenta.",
                "CareLink Connect did not accept this account."
            )
            return false
        }
    }

    func restore() async {
        if usesConnect {
            status = .connected
            return
        }
        guard authentication.hasStoredToken else {
            status = .disconnected
            return
        }
        status = .checking
        do {
            _ = try await authentication.restore()
            status = .connected
            lastError = nil
        } catch CareLinkAPIError.authenticationRequired {
            status = .sessionExpired
            lastError = L10n.t("La sessió de CareLink ha caducat. Torna a identificar-te.", "La sesión de CareLink ha caducado. Vuelve a identificarte.", "Your CareLink session has expired. Sign in again.")
        } catch {
            // A network outage must not destroy a valid saved session.
            status = .connected
            lastError = L10n.t("No s’ha pogut comprovar CareLink. Conservem la sessió per tornar-ho a provar.", "No se ha podido comprobar CareLink. Conservamos la sesión para volver a intentarlo.", "CareLink could not be checked. The session has been kept so you can try again.")
        }
    }

    /// Best-effort foreground maintenance. Network failures preserve the saved
    /// credential; only an explicit CareLink rejection expires the session.
    func maintain() async {
        guard !usesConnect, authentication.hasStoredToken else { return }
        do {
            _ = try await authentication.restore()
            status = .connected
            lastError = nil
        } catch CareLinkAPIError.authenticationRequired {
            status = .sessionExpired
            lastError = L10n.t("La sessió de CareLink ha caducat. Torna a identificar-te.", "La sesión de CareLink ha caducado. Vuelve a identificarte.", "Your CareLink session has expired. Sign in again.")
        } catch {
            // Connectivity may be temporarily unavailable while the app moves
            // between foreground and background. Keep the known credential.
        }
    }

    func beginLogin() {
        lastError = nil
        status = .authenticating
        showsLogin = true
    }

    func reportMissingBrowserSession() {
        lastError = L10n.t("Encara no s’ha trobat una sessió CareLink activa.", "Todavía no se ha encontrado una sesión CareLink activa.", "No active CareLink session has been found yet.")
    }

    func accept(credential: CareLinkStoredCredential) async -> Bool {
        status = .verifying
        do {
            try await authentication.accept(credential: credential)
            status = .connected
            lastError = nil
            showsLogin = false
            return true
        } catch {
            status = .authenticating
            lastError = L10n.t("CareLink encara no ha completat la sessió. Acaba el login i torna a comprovar-la.", "CareLink todavía no ha completado la sesión. Termina el inicio de sesión y vuelve a comprobarla.", "CareLink has not completed the session yet. Finish signing in and check again.")
            return false
        }
    }

    func disconnect() {
        authentication.disconnect()
        Task { await connect.disconnect() }
        usesConnect = false
        status = .disconnected
        lastError = nil
    }

    /// Ends only CareLink Connect; a saved patient web session keeps working.
    func disconnectConnect() {
        Task { await connect.disconnect() }
        usesConnect = false
        status = authentication.hasStoredToken ? .connected : .disconnected
        lastError = nil
    }

    /// Chooses the sign-in offered next time; it does not end a session.
    func setPrefersConnect(_ value: Bool) {
        prefersConnect = value
        UserDefaults.standard.set(value, forKey: Self.prefersConnectKey)
    }

    func saveLogin(username: String, password: String) throws {
        let normalizedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedUsername.isEmpty, !password.isEmpty else {
            throw CareLinkSavedLoginError.invalidData
        }
        try savedLoginStore.save(CareLinkSavedLogin(username: normalizedUsername, password: password))
        hasSavedLogin = true
    }

    func savedLoginForUse() throws -> CareLinkSavedLogin {
        try savedLoginStore.read(prompt: L10n.t(
            "Autoritza l’accés a les dades de CareLink",
            "Autoriza el acceso a los datos de CareLink",
            "Authorize access to your CareLink details"
        ))
    }

    func deleteSavedLogin() {
        savedLoginStore.delete()
        hasSavedLogin = false
    }

    func latestSnapshot() async throws -> CareLinkSnapshot {
        if usesConnect {
            do {
                let payload = try await connect.latestPayload()
                let snapshot = try CareLinkAPI.snapshot(from: payload, now: Date())
                connectRefusals = 0
                status = .connected
                lastError = nil
                return snapshot
            } catch CareLinkAPIError.authenticationRequired {
                usesConnect = connect.hasCredential
                // Connect renews itself: one refused request (a server glitch) must not stop every
                // later refresh. Three in a row mean the access is gone, so ask to sign in again.
                connectRefusals += 1
                // With Connect gone, a stored patient web session still works: the next refresh uses it.
                status = connect.hasCredential
                    ? (connectRefusals < 3 ? .connected : .sessionExpired)
                    : (authentication.hasStoredToken ? .connected : .sessionExpired)
                throw CareLinkAPIError.authenticationRequired
            }
        }
        guard authentication.hasStoredToken else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        guard let credential = await authentication.credentialForRequest() else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        do {
            let snapshot = try await CareLinkAPI(credential: credential).latestSnapshot()
            status = .connected
            lastError = nil
            return snapshot
        } catch CareLinkAPIError.authenticationRequired {
            do {
                status = .verifying
                _ = try await authentication.renew(previousToken: credential.token)
                guard let renewedCredential = authentication.storedCredential else {
                    throw CareLinkAPIError.authenticationRequired
                }
                let snapshot = try await CareLinkAPI(credential: renewedCredential).latestSnapshot()
                status = .connected
                lastError = nil
                return snapshot
            } catch CareLinkAPIError.authenticationRequired {
                status = .sessionExpired
                throw CareLinkAPIError.authenticationRequired
            } catch {
                // A failed renewal caused by connectivity or a temporary SSO
                // outage must not discard an otherwise recoverable session.
                status = .connected
                throw error
            }
        }
    }

    func glucoseHistory(from start: Date, to end: Date) async throws -> [GlucoseSample] {
        if usesConnect {
            // History uses the patient web session when one also exists. Its
            // failures must not change the status of the Connect session.
            guard authentication.hasStoredToken,
                  let credential = await authentication.credentialForRequest() else {
                throw CareLinkAPIError.historyRequiresPatientSession
            }
            do {
                return try await CareLinkAPI(credential: credential).glucoseHistory(from: start, to: end)
            } catch CareLinkAPIError.authenticationRequired {
                throw CareLinkAPIError.historyRequiresPatientSession
            }
        }
        guard authentication.hasStoredToken else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        guard let credential = await authentication.credentialForRequest() else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        do {
            let history = try await CareLinkAPI(credential: credential).glucoseHistory(from: start, to: end)
            status = .connected
            lastError = nil
            return history
        } catch CareLinkAPIError.authenticationRequired {
            do {
                status = .verifying
                _ = try await authentication.renew(previousToken: credential.token)
                guard let renewedCredential = authentication.storedCredential else {
                    throw CareLinkAPIError.authenticationRequired
                }
                let history = try await CareLinkAPI(credential: renewedCredential)
                    .glucoseHistory(from: start, to: end)
                status = .connected
                lastError = nil
                return history
            } catch CareLinkAPIError.authenticationRequired {
                status = .sessionExpired
                throw CareLinkAPIError.authenticationRequired
            } catch {
                status = .connected
                throw error
            }
        }
    }

}

@MainActor
private final class CareLinkPatientAuthentication {
    private let tokenStore = CareLinkTokenStore()
    private var lastProactiveRenewalAttempt: Date?

    var storedCredential: CareLinkStoredCredential? { tokenStore.read() }
    var hasStoredToken: Bool { storedCredential != nil }

    func accept(credential: CareLinkStoredCredential) async throws {
        try await verify(credential: credential)
        try tokenStore.save(credential)
    }

    func restore() async throws -> String {
        guard let credential = storedCredential else { throw CareLinkAPIError.authenticationRequired }
        do {
            try await verify(credential: credential)
            return await proactivelyRenewIfNeeded(credential.token)
        } catch CareLinkAPIError.authenticationRequired {
            return try await renew(previousToken: credential.token)
        }
    }

    /// Returns the complete credential so requests carry both the bearer token
    /// and the SSO cookies. A failed preventive renewal never discards the
    /// credential that CareLink has not rejected yet.
    func credentialForRequest(now: Date = Date()) async -> CareLinkStoredCredential? {
        guard let credential = storedCredential else { return nil }
        let token = await proactivelyRenewIfNeeded(credential.token, now: now)
        if let refreshed = storedCredential, refreshed.token == token { return refreshed }
        return credential.merging(token: token, cookies: [])
    }

    func renew(previousToken: String) async throws -> String {
        let previousCredential = storedCredential ?? CareLinkStoredCredential(token: previousToken)
        let credential: CareLinkStoredCredential
        do {
            credential = try await CareLinkPatientReauthentication().renew(credential: previousCredential)
        } catch {
            credential = try await CareLinkPatientSilentLogin().renew(credential: previousCredential)
        }
        try await verify(credential: credential)
        try tokenStore.save(credential)
        return credential.token
    }

    func disconnect() {
        tokenStore.delete()
    }

    private func verify(credential: CareLinkStoredCredential) async throws {
        guard let url = URL(string: "https://carelink.minimed.eu/patient/users/me") else {
            throw CareLinkSessionError.invalidURL
        }
        credential.install(in: CareLinkHTTP.cookies)
        var request = URLRequest(url: url)
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue(credential.cookieHeader(for: url), forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let (_, response) = try await CareLinkHTTP.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 {
            CareLinkAuthTrace.shared.record("verificació HTTP \(http.statusCode), \(CareLinkPatientToken.remainingDescription(credential.token))")
            throw CareLinkAPIError.authenticationRequired
        }
        guard (200..<300).contains(http.statusCode) else { throw CareLinkAPIError.http(http.statusCode) }
    }

    private func proactivelyRenewIfNeeded(_ token: String, now: Date = Date()) async -> String {
        guard CareLinkPatientToken.shouldRenew(token, now: now) else { return token }
        if let lastProactiveRenewalAttempt,
           now.timeIntervalSince(lastProactiveRenewalAttempt) < 300 {
            return token
        }
        lastProactiveRenewalAttempt = now
        do {
            return try await renew(previousToken: token)
        } catch {
            // The current credential remains authoritative until CareLink
            // actually rejects it. A preventive refresh is best-effort only.
            return token
        }
    }
}

private struct CareLinkPatientReauthentication {
    func renew(credential: CareLinkStoredCredential) async throws -> CareLinkStoredCredential {
        let url = URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!
        credential.install(in: CareLinkHTTP.cookies)
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 20
        )
        request.httpMethod = "POST"
        request.httpBody = Data()
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("https://carelink.minimed.eu/app/home", forHTTPHeaderField: "Referer")
        request.setValue(credential.cookieHeader(for: url), forHTTPHeaderField: "Cookie")
        request.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await CareLinkHTTP.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 {
            CareLinkAuthTrace.shared.record("renovació (reauth) HTTP \(http.statusCode), \(CareLinkPatientToken.remainingDescription(credential.token))")
            throw CareLinkAPIError.authenticationRequired
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CareLinkAPIError.http(http.statusCode)
        }
        let rotatedCookies = CareLinkReauthenticationResponse.cookies(response: http) +
            CareLinkStoredCredential.capturedCookies(from: CareLinkHTTP.cookies)
        guard let token = CareLinkReauthenticationResponse.token(
            data: data,
            response: http,
            additionalCookies: rotatedCookies
        ),
              CareLinkPatientToken.isBetterReplacement(token, than: credential.token) else {
            CareLinkAuthTrace.shared.record("renovació (reauth) sense token nou, \(CareLinkPatientToken.remainingDescription(credential.token))")
            throw CareLinkAPIError.authenticationRequired
        }
        return credential.merging(token: token, cookies: rotatedCookies)
    }
}

enum CareLinkReauthenticationResponse {
    static func cookies(response: HTTPURLResponse) -> [CareLinkStoredCookie] {
        let fields = response.allHeaderFields.reduce(into: [String: String]()) { result, item in
            guard let key = item.key as? String, let value = item.value as? String else { return }
            result[key] = value
        }
        return HTTPCookie.cookies(
            withResponseHeaderFields: fields,
            for: response.url ?? URL(string: "https://carelink.minimed.eu")!
        ).map(CareLinkStoredCookie.init)
    }

    static func token(
        data: Data,
        response: HTTPURLResponse,
        additionalCookies: [CareLinkStoredCookie] = []
    ) -> String? {
        var candidates: [String] = []
        if let authorization = response.value(forHTTPHeaderField: "Authorization") {
            let value = authorization.replacingOccurrences(of: "Bearer ", with: "", options: [.caseInsensitive, .anchored])
            if CareLinkPatientToken.expiration(value) != nil { candidates.append(value) }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: response.allHeaderFields.reduce(into: [:]) { result, item in
            guard let key = item.key as? String, let value = item.value as? String else { return }
            result[key] = value
        }, for: response.url ?? URL(string: "https://carelink.minimed.eu")!)
        let cookieTokens = cookies.map(CareLinkStoredCookie.init) + additionalCookies
        candidates.append(contentsOf: cookieTokens
            .filter { $0.name == "auth_tmp_token" }
            .map(\.value))
        if let object = try? JSONSerialization.jsonObject(with: data),
           let value = findToken(in: object) { candidates.append(value) }
        if let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           CareLinkPatientToken.expiration(value) != nil { candidates.append(value) }
        return candidates
            .filter { CareLinkPatientToken.isValid($0) }
            .max {
                (CareLinkPatientToken.expiration($0) ?? .distantPast) <
                    (CareLinkPatientToken.expiration($1) ?? .distantPast)
            }
    }

    private static func findToken(in value: Any) -> String? {
        if let dictionary = value as? [String: Any] {
            for key in ["auth_tmp_token", "access_token", "accessToken", "token"] {
                if let token = dictionary[key] as? String,
                   CareLinkPatientToken.expiration(token) != nil { return token }
            }
            for child in dictionary.values {
                if let token = findToken(in: child) { return token }
            }
        } else if let array = value as? [Any] {
            for child in array {
                if let token = findToken(in: child) { return token }
            }
        }
        return nil
    }
}

@MainActor
private final class CareLinkPatientSilentLogin {
    func renew(credential: CareLinkStoredCredential) async throws -> CareLinkStoredCredential {
        let configuration = WKWebViewConfiguration.careLink(dataStore: .default())
        let cookieStore = configuration.websiteDataStore.httpCookieStore
        for storedCookie in credential.cookies where storedCookie.name != "auth_tmp_token" {
            if let cookie = storedCookie.httpCookie {
                await cookieStore.setCookiePersistently(cookie)
            }
        }
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let loginURL = URL(string: "https://carelink.minimed.eu/patient/sso/login?country=es&lang=es")!
        webView.load(URLRequest(url: loginURL, timeoutInterval: 20))

        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(500))
            let cookies = await cookieStore.allCookies()
            if let token = cookies.filter({
                $0.name == "auth_tmp_token" &&
                    $0.domain.hasSuffix("minimed.eu") &&
                    !$0.value.isEmpty &&
                    CareLinkPatientToken.isBetterReplacement($0.value, than: credential.token)
            }).max(by: {
                (CareLinkPatientToken.expiration($0.value) ?? .distantPast) <
                    (CareLinkPatientToken.expiration($1.value) ?? .distantPast)
            })?.value {
                webView.stopLoading()
                return credential.merging(
                    token: token,
                    cookies: cookies
                        .filter { $0.domain.hasSuffix("minimed.eu") }
                        .map(CareLinkStoredCookie.init)
                )
            }
        }
        webView.stopLoading()
        CareLinkAuthTrace.shared.record("login silenciós sense token en 20 s, \(CareLinkPatientToken.remainingDescription(credential.token))")
        throw CareLinkAPIError.unavailable
    }
}

private extension WKHTTPCookieStore {
    func setCookiePersistently(_ cookie: HTTPCookie) async {
        await withCheckedContinuation { continuation in
            setCookie(cookie) { continuation.resume() }
        }
    }
}

enum CareLinkPatientToken {
    static func expiration(_ token: String) -> Date? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var encoded = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        encoded.append(String(repeating: "=", count: (4 - encoded.count % 4) % 4))
        guard let data = Data(base64Encoded: encoded),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let expiration = (payload["exp"] as? NSNumber)?.doubleValue else { return nil }
        return Date(timeIntervalSince1970: expiration)
    }

    /// "token caduca en 42 min" / "token caducat fa 15 min", for diagnostics.
    static func remainingDescription(_ token: String, now: Date = Date()) -> String {
        guard let expiration = expiration(token) else { return "token sense caducitat llegible" }
        let minutes = Int(expiration.timeIntervalSince(now) / 60)
        return minutes >= 0 ? "token caduca en \(minutes) min" : "token caducat fa \(-minutes) min"
    }

    static func isValid(_ token: String, now: Date = Date()) -> Bool {
        expiration(token).map { $0 > now.addingTimeInterval(30) } ?? false
    }

    static func shouldRenew(_ token: String, now: Date = Date()) -> Bool {
        guard let expiration = expiration(token), expiration > now else { return false }
        return expiration.timeIntervalSince(now) <= 60 * 60
    }

    static func isBetterReplacement(_ candidate: String, than current: String, now: Date = Date()) -> Bool {
        guard isValid(candidate, now: now),
              let candidateExpiration = expiration(candidate),
              let currentExpiration = expiration(current) else { return false }
        return candidate != current && candidateExpiration > currentExpiration
    }
}

private enum CareLinkSessionError: Error {
    case invalidURL
    case authenticationFailed
}

struct CareLinkStoredCookie: Codable, Equatable {
    let name: String
    let value: String
    let domain: String
    let path: String
    let expiresAt: Date?
    let secure: Bool
    let httpOnly: Bool?

    init(
        name: String,
        value: String,
        domain: String,
        path: String = "/",
        expiresAt: Date? = nil,
        secure: Bool = true,
        httpOnly: Bool? = nil
    ) {
        self.name = name
        self.value = value
        self.domain = domain
        self.path = path
        self.expiresAt = expiresAt
        self.secure = secure
        self.httpOnly = httpOnly
    }

    init(_ cookie: HTTPCookie) {
        name = cookie.name
        value = cookie.value
        domain = cookie.domain
        path = cookie.path
        expiresAt = cookie.expiresDate
        secure = cookie.isSecure
        httpOnly = cookie.isHTTPOnly
    }

    private var isExpired: Bool { expiresAt.map { $0 <= Date() } ?? false }
    fileprivate var identity: String { "\(domain.lowercased())|\(path)|\(name)" }
    fileprivate func matches(_ host: String) -> Bool {
        guard !isExpired else { return false }
        let normalized = domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return host == normalized || host.hasSuffix(".\(normalized)")
    }


    var httpCookie: HTTPCookie? {
        guard !isExpired else { return nil }
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path,
            .secure: secure ? "TRUE" : "FALSE"
        ]
        if let expiresAt { properties[.expires] = expiresAt }
        if httpOnly == true { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        return HTTPCookie(properties: properties)
    }
}

struct CareLinkStoredCredential: Codable, Equatable {
    let token: String
    let cookies: [CareLinkStoredCookie]

    init(token: String, cookies: [CareLinkStoredCookie] = []) {
        self.token = token
        self.cookies = cookies
    }

    func merging(token: String, cookies newCookies: [CareLinkStoredCookie]) -> CareLinkStoredCredential {
        var merged: [String: CareLinkStoredCookie] = [:]
        for cookie in cookies { merged[cookie.identity] = cookie }
        for cookie in newCookies { merged[cookie.identity] = cookie }
        return CareLinkStoredCredential(token: token, cookies: Array(merged.values))
    }

    func cookieHeader(for url: URL) -> String {
        guard let host = url.host?.lowercased() else { return "" }
        var values: [String: String] = [:]
        for cookie in cookies where cookie.matches(host) { values[cookie.name] = cookie.value }
        if host == "carelink.minimed.eu" {
            values["auth_tmp_token"] = token
            values["application_country"] = values["application_country"] ?? "es"
            values["application_language"] = values["application_language"] ?? "es"
        }
        return values.keys.sorted().map { "\($0)=\(values[$0]!)" }.joined(separator: "; ")
    }

    func install(in storage: HTTPCookieStorage) {
        for cookie in cookies.compactMap(\.httpCookie) {
            storage.setCookie(cookie)
        }
        if let url = URL(string: "https://carelink.minimed.eu"),
           let tokenCookie = CareLinkStoredCookie(
               name: "auth_tmp_token",
               value: token,
               domain: url.host ?? "carelink.minimed.eu"
           ).httpCookie {
            storage.setCookie(tokenCookie)
        }
    }

    fileprivate static func capturedCookies(from storage: HTTPCookieStorage) -> [CareLinkStoredCookie] {
        (storage.cookies ?? [])
            .filter {
                let domain = $0.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
                return domain == "minimed.eu" || domain.hasSuffix(".minimed.eu")
            }
            .map(CareLinkStoredCookie.init)
    }
}

private struct CareLinkTokenStore {
    private let service = "com.katibu.glycosport.carelink"
    private let account = "eu-access-token"

    func save(_ credential: CareLinkStoredCredential) throws {
        let data = try JSONEncoder().encode(credential)
        let identity: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let updated = SecItemUpdate(
            identity as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updated == errSecSuccess { return }
        guard updated == errSecItemNotFound else { throw CareLinkSessionError.authenticationFailed }
        var query = identity
        query.merge([
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data
        ]) { _, new in new }
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else {
            throw CareLinkSessionError.authenticationFailed
        }
    }

    func read() -> CareLinkStoredCredential? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        if let credential = try? JSONDecoder().decode(CareLinkStoredCredential.self, from: data),
           CareLinkPatientToken.expiration(credential.token) != nil {
            return credential
        }
        // Migration from versions that stored only the raw JWT.
        guard let token = String(data: data, encoding: .utf8), CareLinkPatientToken.expiration(token) != nil else { return nil }
        return CareLinkStoredCredential(token: token)
    }

    func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
