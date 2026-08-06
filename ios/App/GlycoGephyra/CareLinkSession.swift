import Foundation
import Security

struct CareLinkCookie: Codable, Equatable, Sendable {
    let name: String
    let value: String
    let domain: String
    let path: String
    let expiresAt: Date?
    let isSecure: Bool

    init(name: String, value: String, domain: String, path: String = "/", expiresAt: Date? = nil, isSecure: Bool = true) {
        self.name = name
        self.value = value
        self.domain = domain
        self.path = path
        self.expiresAt = expiresAt
        self.isSecure = isSecure
    }

    init(_ cookie: HTTPCookie) {
        name = cookie.name
        value = cookie.value
        domain = cookie.domain
        path = cookie.path
        expiresAt = cookie.expiresDate
        isSecure = cookie.isSecure
    }

    var isExpired: Bool { expiresAt.map { $0 <= Date() } ?? false }

    var httpCookie: HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name,
            .value: value,
            .domain: domain,
            .path: path
        ]
        if let expiresAt { properties[.expires] = expiresAt }
        if isSecure { properties[.secure] = "TRUE" }
        return HTTPCookie(properties: properties)
    }
}

struct CareLinkCredential: Codable, Equatable, Sendable {
    let token: String
    let cookies: [CareLinkCookie]

    init(token: String, cookies: [CareLinkCookie] = []) {
        self.token = token
        self.cookies = cookies
    }

    func cookieHeader(for url: URL) -> String {
        guard let host = url.host?.lowercased() else { return "" }
        var values: [String: String] = [:]
        for cookie in cookies where !cookie.isExpired && Self.matches(cookieDomain: cookie.domain, host: host) {
            values[cookie.name] = cookie.value
        }
        if host == "carelink.minimed.eu" {
            values["auth_tmp_token"] = token
            values["application_language"] = values["application_language"] ?? "es"
            values["application_country"] = values["application_country"] ?? "es"
        }
        return values.keys.sorted().map { "\($0)=\(values[$0]!)" }.joined(separator: "; ")
    }

    private static func matches(cookieDomain: String, host: String) -> Bool {
        let domain = cookieDomain.lowercased()
        if domain.hasPrefix(".") {
            let bareDomain = String(domain.dropFirst())
            return host == bareDomain || host.hasSuffix(domain)
        }
        return host == domain
    }

    func merging(token newToken: String?, cookies newCookies: [CareLinkCookie]) -> CareLinkCredential {
        var merged = Dictionary(uniqueKeysWithValues: cookies.map { ("\($0.name)|\($0.domain)|\($0.path)", $0) })
        for cookie in newCookies {
            let key = "\(cookie.name)|\(cookie.domain)|\(cookie.path)"
            if cookie.isExpired { merged.removeValue(forKey: key) } else { merged[key] = cookie }
        }
        return CareLinkCredential(token: newToken ?? token, cookies: merged.values.sorted { $0.name < $1.name })
    }
}

struct CareLinkCookieMetadata: Codable, Equatable, Sendable {
    let name: String
    let domain: String
    let expiresAt: Date?
    let isHTTPOnly: Bool
    let isSecure: Bool

    init(_ cookie: HTTPCookie) {
        name = cookie.name
        domain = cookie.domain
        expiresAt = cookie.expiresDate
        isHTTPOnly = cookie.isHTTPOnly
        isSecure = cookie.isSecure
    }

    init(_ cookie: CareLinkCookie) {
        name = cookie.name
        domain = cookie.domain
        expiresAt = cookie.expiresAt
        isHTTPOnly = false
        isSecure = cookie.isSecure
    }
}

struct CareLinkDiagnosticEvent: Codable, Equatable, Sendable {
    let date: Date
    let operation: String
    let result: String
    let detail: String?
}

struct CareLinkDiagnostics: Codable, Equatable, Sendable {
    var tokenExpiresAt: Date?
    var cookies: [CareLinkCookieMetadata]
    var events: [CareLinkDiagnosticEvent]

    static let empty = CareLinkDiagnostics(tokenExpiresAt: nil, cookies: [], events: [])

    var report: String {
        let formatter = ISO8601DateFormatter()
        var lines = ["GlycoGephyra CareLink diagnostics", "Generated: \(formatter.string(from: Date()))"]
        lines.append("Token expires: \(tokenExpiresAt.map(formatter.string(from:)) ?? "unknown")")
        lines.append("Cookies (names and domains only):")
        if cookies.isEmpty { lines.append("- none captured") }
        for cookie in cookies.sorted(by: { ($0.domain, $0.name) < ($1.domain, $1.name) }) {
            let expiry = cookie.expiresAt.map(formatter.string(from:)) ?? "session"
            lines.append("- \(cookie.name) @ \(cookie.domain), expires=\(expiry), httpOnly=\(cookie.isHTTPOnly), secure=\(cookie.isSecure)")
        }
        lines.append("Events:")
        if events.isEmpty { lines.append("- none") }
        for event in events {
            let suffix = event.detail.map { " (\($0))" } ?? ""
            lines.append("- \(formatter.string(from: event.date)) \(event.operation): \(event.result)\(suffix)")
        }
        return lines.joined(separator: "\n")
    }
}

@MainActor
final class CareLinkSession: ObservableObject {
    enum Status: Equatable {
        case disconnected, checking, authenticating, verifying, connected, sessionExpired

        var description: String {
            switch self {
            case .disconnected: "No connectat"
            case .checking: "Comprovant sessió"
            case .authenticating: "Autenticant"
            case .verifying: "Verificant"
            case .connected: "Connectat"
            case .sessionExpired: "Sessió caducada"
            }
        }
    }

    @Published private(set) var status: Status = .disconnected
    @Published private(set) var lastError: String?
    @Published private(set) var diagnostics: CareLinkDiagnostics
    @Published var showsLogin = false

    private let tokenStore = CareLinkTokenStore()
    private let diagnosticsKey = "carelink.safeDiagnostics.v1"

    init() {
        diagnostics = Self.loadDiagnostics()
        if tokenStore.read() != nil {
            status = .checking
        }
    }

    func restore() async {
        guard var credential = tokenStore.read() else {
            record("restore", result: "no_credential")
            status = .disconnected
            return
        }
        record("restore", result: "credential_found", credential: credential)
        status = .checking
        do {
            if Self.shouldRefresh(token: credential.token) {
                credential = try await refreshProactively(credential: credential)
            }
            let statusCode = try await verify(credential: credential)
            record("verify", result: "http_\(statusCode)", credential: credential)
            try tokenStore.save(credential)
            status = .connected
            lastError = nil
        } catch CareLinkAPIError.authenticationRequired {
            do {
                credential = try await refresh(credential: credential)
                let statusCode = try await verify(credential: credential)
                record("verify_after_refresh", result: "http_\(statusCode)", credential: credential)
                try tokenStore.save(credential)
                status = .connected
                lastError = nil
            } catch CareLinkAPIError.authenticationRequired {
                record("restore", result: "authentication_required")
                status = .sessionExpired
                lastError = "La sessió de CareLink ha caducat. Torna a identificar-te."
            } catch {
                record("restore", result: Self.safeError(error))
                status = .connected
                lastError = "No s’ha pogut renovar CareLink. Conservem la sessió per tornar-ho a provar."
            }
        } catch {
            record("restore", result: Self.safeError(error))
            // A network outage must not destroy a valid saved session.
            status = .connected
            lastError = "No s’ha pogut comprovar CareLink. Conservem la sessió per tornar-ho a provar."
        }
    }

    func beginLogin() {
        lastError = nil
        status = .authenticating
        showsLogin = true
    }

    func reportMissingBrowserSession() {
        record("login", result: "missing_browser_session")
        lastError = "Encara no s’ha trobat una sessió CareLink activa."
    }

    func accept(credential: CareLinkCredential, cookieMetadata: [CareLinkCookieMetadata]) async -> Bool {
        record("login", result: "cookies_captured", credential: credential, cookies: cookieMetadata)
        status = .verifying
        do {
            let statusCode = try await verify(credential: credential)
            record("login_verify", result: "http_\(statusCode)", credential: credential)
            try tokenStore.save(credential)
            status = .connected
            lastError = nil
            showsLogin = false
            return true
        } catch {
            record("login_verify", result: Self.safeError(error), credential: credential)
            status = .authenticating
            lastError = "CareLink encara no ha completat la sessió. Acaba el login i torna a comprovar-la."
            return false
        }
    }

    func disconnect() {
        record("disconnect", result: "user_requested")
        tokenStore.delete()
        status = .disconnected
        lastError = nil
    }

    func latestReading() async throws -> GlucoseReading {
        try await latestSnapshot().reading
    }

    func latestSnapshot() async throws -> CareLinkSnapshot {
        guard var credential = tokenStore.read() else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        do {
            if Self.shouldRefresh(token: credential.token) {
                record("reading", result: "refresh_required", credential: credential)
                credential = try await refreshProactively(credential: credential)
            }
            let snapshot = try await CareLinkAPI(credential: credential).latestSnapshot()
            record("reading", result: "success", credential: credential)
            return snapshot
        } catch CareLinkAPIError.authenticationRequired {
            record("reading", result: "authentication_required", credential: credential)
            do {
                credential = try await refresh(credential: credential)
                let snapshot = try await CareLinkAPI(credential: credential).latestSnapshot()
                record("reading_after_refresh", result: "success", credential: credential)
                return snapshot
            } catch CareLinkAPIError.authenticationRequired {
                record("reading_after_refresh", result: "authentication_required", credential: credential)
                status = .sessionExpired
                throw CareLinkAPIError.authenticationRequired
            }
        } catch {
            record(
                "reading",
                result: Self.safeError(error),
                detail: Self.safeDetail(error),
                credential: credential
            )
            throw error
        }
    }

    private func refresh(credential: CareLinkCredential) async throws -> CareLinkCredential {
        status = .verifying
        do {
            let response = try await CareLinkAPI.reauthenticate(credential: credential)
            let refreshed = response.credential
            record(
                "refresh",
                result: "http_\(response.statusCode)",
                detail: "\(response.method),\(response.tokenRotated ? "token_rotated" : "token_unchanged")",
                credential: refreshed,
                cookies: response.responseCookies
            )
            try tokenStore.save(refreshed)
            status = .connected
            lastError = nil
            return refreshed
        } catch CareLinkAPIError.authenticationRequired {
            record("refresh", result: "authentication_required", credential: credential)
            status = .sessionExpired
            throw CareLinkAPIError.authenticationRequired
        } catch {
            record("refresh", result: Self.safeError(error), credential: credential)
            status = .connected
            throw error
        }
    }

    private func refreshProactively(credential: CareLinkCredential) async throws -> CareLinkCredential {
        do {
            return try await refresh(credential: credential)
        } catch CareLinkAPIError.authenticationRequired where Self.tokenIsValid(credential.token) {
            record("refresh", result: "rejected_current_token_valid", credential: credential)
            status = .connected
            return credential
        }
    }

    private static func shouldRefresh(token: String, now: Date = Date()) -> Bool {
        guard let dates = tokenDates(token) else { return true }
        // CareLink's patient UI rotates this short-lived token regularly while it
        // is still valid. Waiting until expiry makes /reauth reject the session.
        return now.timeIntervalSince(dates.issuedAt) >= 5 * 60 ||
            dates.expiresAt.timeIntervalSince(now) < 30 * 60
    }

    private static func tokenExpiration(_ token: String) -> Date? {
        tokenDates(token)?.expiresAt
    }

    private static func tokenIsValid(_ token: String, now: Date = Date()) -> Bool {
        tokenExpiration(token).map { $0 > now.addingTimeInterval(30) } ?? false
    }

    private static func tokenDates(_ token: String) -> (issuedAt: Date, expiresAt: Date)? {
        let parts = token.split(separator: ".")
        guard parts.count > 1 else { return nil }
        var encoded = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        encoded.append(String(repeating: "=", count: (4 - encoded.count % 4) % 4))
        guard let data = Data(base64Encoded: encoded),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let issuedAt = (payload["iat"] as? NSNumber)?.doubleValue,
              let expiration = (payload["exp"] as? NSNumber)?.doubleValue else { return nil }
        return (Date(timeIntervalSince1970: issuedAt), Date(timeIntervalSince1970: expiration))
    }

    private func verify(credential: CareLinkCredential) async throws -> Int {
        guard let url = URL(string: "https://carelink.minimed.eu/patient/users/me") else {
            throw CareLinkSessionError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue(credential.cookieHeader(for: url), forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw CareLinkAPIError.authenticationRequired
        }
        guard (200..<300).contains(http.statusCode) else { throw CareLinkAPIError.http(http.statusCode) }
        return http.statusCode
    }

    func clearDiagnostics() {
        diagnostics = .empty
        UserDefaults.standard.removeObject(forKey: diagnosticsKey)
    }

    private func record(
        _ operation: String,
        result: String,
        detail: String? = nil,
        credential: CareLinkCredential? = nil,
        cookies: [CareLinkCookieMetadata]? = nil
    ) {
        if let credential {
            diagnostics.tokenExpiresAt = Self.tokenExpiration(credential.token)
            if cookies == nil {
                diagnostics.cookies = credential.cookies.map(CareLinkCookieMetadata.init)
            }
        }
        if let cookies { diagnostics.cookies = cookies }
        diagnostics.events.append(.init(date: Date(), operation: operation, result: result, detail: detail))
        diagnostics.events = Array(diagnostics.events.suffix(30))
        if let data = try? JSONEncoder().encode(diagnostics) {
            UserDefaults.standard.set(data, forKey: diagnosticsKey)
        }
    }

    private static func loadDiagnostics() -> CareLinkDiagnostics {
        guard let data = UserDefaults.standard.data(forKey: "carelink.safeDiagnostics.v1"),
              let diagnostics = try? JSONDecoder().decode(CareLinkDiagnostics.self, from: data) else { return .empty }
        return diagnostics
    }

    private static func safeError(_ error: Error) -> String {
        if let error = error as? CareLinkAPIError {
            switch error {
            case .authenticationRequired: return "authentication_required"
            case .unavailable: return "network_unavailable"
            case .invalidResponse: return "invalid_response"
            case .http(let status): return "http_\(status)"
            }
        }
        return "local_error"
    }

    private static func safeDetail(_ error: Error) -> String? {
        guard case CareLinkAPIError.invalidResponse(let detail) = error else { return nil }
        return detail
    }
}

private enum CareLinkSessionError: Error {
    case invalidURL
    case authenticationFailed
}

private struct CareLinkTokenStore {
    private let service = "com.katibu.glycogephyra.carelink"
    private let account = "eu-access-token"

    func save(_ credential: CareLinkCredential) throws {
        let data = try JSONEncoder().encode(credential)
        delete()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data
        ]
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else {
            throw CareLinkSessionError.authenticationFailed
        }
    }

    func read() -> CareLinkCredential? {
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
        if let credential = try? JSONDecoder().decode(CareLinkCredential.self, from: data) {
            return credential
        }
        // Migrate sessions created before cookies were persisted.
        guard let token = String(data: data, encoding: .utf8), !token.isEmpty else { return nil }
        return CareLinkCredential(token: token)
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
