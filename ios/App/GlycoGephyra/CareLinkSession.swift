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
    @Published private(set) var lastError: String?
    @Published var showsLogin = false

    private let authentication = CareLinkPatientAuthentication()

    init() {
        if authentication.hasStoredToken {
            status = .checking
        }
    }

    func restore() async {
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

    func beginLogin() {
        lastError = nil
        status = .authenticating
        showsLogin = true
    }

    func reportMissingBrowserSession() {
        lastError = L10n.t("Encara no s’ha trobat una sessió CareLink activa.", "Todavía no se ha encontrado una sesión CareLink activa.", "No active CareLink session has been found yet.")
    }

    func accept(token: String) async -> Bool {
        status = .verifying
        do {
            try await authentication.accept(token: token)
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
        status = .disconnected
        lastError = nil
    }

    func latestReading() async throws -> GlucoseReading {
        try await latestSnapshot().reading
    }

    func latestSnapshot() async throws -> CareLinkSnapshot {
        guard authentication.hasStoredToken else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        let token = await authentication.tokenForRequest()
        do {
            return try await CareLinkAPI(token: token).latestSnapshot()
        } catch CareLinkAPIError.authenticationRequired {
            do {
                status = .verifying
                let renewedToken = try await authentication.renew(previousToken: token)
                let snapshot = try await CareLinkAPI(token: renewedToken).latestSnapshot()
                status = .connected
                lastError = nil
                return snapshot
            } catch CareLinkAPIError.authenticationRequired {
                status = .sessionExpired
                throw CareLinkAPIError.authenticationRequired
            }
        }
    }

}

@MainActor
private final class CareLinkPatientAuthentication {
    private let tokenStore = CareLinkTokenStore()
    private var lastProactiveRenewalAttempt: Date?

    var storedToken: String? { tokenStore.read() }
    var hasStoredToken: Bool { storedToken != nil }

    func accept(token: String) async throws {
        try await verify(token: token)
        try tokenStore.save(token)
    }

    func restore() async throws -> String {
        guard let token = storedToken else { throw CareLinkAPIError.authenticationRequired }
        do {
            try await verify(token: token)
            return await proactivelyRenewIfNeeded(token)
        } catch CareLinkAPIError.authenticationRequired {
            return try await renew(previousToken: token)
        }
    }

    /// Returns the best usable credential without allowing a failed preventive
    /// renewal to invalidate a token that is still accepted by CareLink.
    func tokenForRequest(now: Date = Date()) async -> String {
        guard let token = storedToken else { return "" }
        return await proactivelyRenewIfNeeded(token, now: now)
    }

    func renew(previousToken: String) async throws -> String {
        let token: String
        do {
            token = try await CareLinkPatientReauthentication().renew(currentToken: previousToken)
        } catch {
            token = try await CareLinkPatientSilentLogin().renew(previousToken: previousToken)
        }
        try await verify(token: token)
        try tokenStore.save(token)
        return token
    }

    func disconnect() {
        tokenStore.delete()
    }

    private func verify(token: String) async throws {
        guard let url = URL(string: "https://carelink.minimed.eu/patient/users/me") else {
            throw CareLinkSessionError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 {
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
            let renewed = try await CareLinkPatientReauthentication().renew(currentToken: token)
            guard CareLinkPatientToken.isBetterReplacement(renewed, than: token, now: now) else {
                return token
            }
            try tokenStore.save(renewed)
            return renewed
        } catch {
            // The current credential remains authoritative until CareLink
            // actually rejects it. A preventive refresh is best-effort only.
            return token
        }
    }
}

private struct CareLinkPatientReauthentication {
    func renew(currentToken: String) async throws -> String {
        let url = URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 20
        )
        request.httpMethod = "POST"
        request.httpBody = Data()
        request.setValue("Bearer \(currentToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("https://carelink.minimed.eu/app/home", forHTTPHeaderField: "Referer")
        request.setValue("auth_tmp_token=\(currentToken); application_country=es; application_language=es", forHTTPHeaderField: "Cookie")
        request.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw CareLinkAPIError.authenticationRequired
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CareLinkAPIError.http(http.statusCode)
        }
        guard let token = CareLinkReauthenticationResponse.token(data: data, response: http),
              CareLinkPatientToken.isValid(token) else {
            throw CareLinkAPIError.authenticationRequired
        }
        return token
    }
}

enum CareLinkReauthenticationResponse {
    static func token(data: Data, response: HTTPURLResponse) -> String? {
        if let authorization = response.value(forHTTPHeaderField: "Authorization") {
            let value = authorization.replacingOccurrences(of: "Bearer ", with: "", options: [.caseInsensitive, .anchored])
            if CareLinkPatientToken.expiration(value) != nil { return value }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: response.allHeaderFields.reduce(into: [:]) { result, item in
            guard let key = item.key as? String, let value = item.value as? String else { return }
            result[key] = value
        }, for: response.url ?? URL(string: "https://carelink.minimed.eu")!)
        if let value = cookies.first(where: { $0.name == "auth_tmp_token" })?.value,
           CareLinkPatientToken.expiration(value) != nil { return value }
        if let object = try? JSONSerialization.jsonObject(with: data),
           let value = findToken(in: object) { return value }
        if let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           CareLinkPatientToken.expiration(value) != nil { return value }
        return nil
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
    func renew(previousToken: String) async throws -> String {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let loginURL = URL(string: "https://carelink.minimed.eu/patient/sso/login?country=es&lang=es")!
        webView.load(URLRequest(url: loginURL, timeoutInterval: 20))

        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(500))
            let cookies = await configuration.websiteDataStore.httpCookieStore.allCookies()
            if let token = cookies.first(where: {
                $0.name == "auth_tmp_token" &&
                    $0.domain.hasSuffix("minimed.eu") &&
                    !$0.value.isEmpty &&
                    $0.value != previousToken &&
                    CareLinkPatientToken.isValid($0.value)
            })?.value {
                webView.stopLoading()
                return token
            }
        }
        webView.stopLoading()
        throw CareLinkAPIError.authenticationRequired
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

private struct CareLinkTokenStore {
    private let service = "com.katibu.glycogephyra.carelink"
    private let account = "eu-access-token"

    func save(_ token: String) throws {
        guard let data = token.data(using: .utf8) else { return }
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

    func read() -> String? {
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
        guard let token = String(data: data, encoding: .utf8),
              CareLinkPatientToken.expiration(token) != nil else { return nil }
        return token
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
