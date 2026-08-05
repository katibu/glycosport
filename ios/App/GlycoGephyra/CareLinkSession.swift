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
}

struct CareLinkCredential: Codable, Equatable, Sendable {
    let token: String
    let cookies: [CareLinkCookie]

    init(token: String, cookies: [CareLinkCookie] = []) {
        self.token = token
        self.cookies = cookies
    }

    var cookieHeader: String {
        var values: [String: String] = [:]
        for cookie in cookies where !cookie.isExpired { values[cookie.name] = cookie.value }
        values["auth_tmp_token"] = token
        values["application_language"] = values["application_language"] ?? "es"
        values["application_country"] = values["application_country"] ?? "es"
        return values.keys.sorted().map { "\($0)=\(values[$0]!)" }.joined(separator: "; ")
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
    @Published var showsLogin = false

    private let tokenStore = CareLinkTokenStore()

    init() {
        if tokenStore.read() != nil {
            status = .checking
        }
    }

    func restore() async {
        guard var credential = tokenStore.read() else {
            status = .disconnected
            return
        }
        status = .checking
        do {
            if Self.shouldRefresh(token: credential.token) {
                credential = try await refresh(credential: credential)
            }
            try await verify(credential: credential)
            try tokenStore.save(credential)
            status = .connected
            lastError = nil
        } catch CareLinkAPIError.authenticationRequired {
            do {
                credential = try await refresh(credential: credential)
                try await verify(credential: credential)
                try tokenStore.save(credential)
                status = .connected
                lastError = nil
            } catch CareLinkAPIError.authenticationRequired {
                status = .sessionExpired
                lastError = "La sessió de CareLink ha caducat. Torna a identificar-te."
            } catch {
                status = .connected
                lastError = "No s’ha pogut renovar CareLink. Conservem la sessió per tornar-ho a provar."
            }
        } catch {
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
        lastError = "Encara no s’ha trobat una sessió CareLink activa."
    }

    func accept(credential: CareLinkCredential) async -> Bool {
        status = .verifying
        do {
            try await verify(credential: credential)
            try tokenStore.save(credential)
            status = .connected
            lastError = nil
            showsLogin = false
            return true
        } catch {
            status = .authenticating
            lastError = "CareLink encara no ha completat la sessió. Acaba el login i torna a comprovar-la."
            return false
        }
    }

    func disconnect() {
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
                credential = try await refresh(credential: credential)
            }
            return try await CareLinkAPI(credential: credential).latestSnapshot()
        } catch CareLinkAPIError.authenticationRequired {
            do {
                credential = try await refresh(credential: credential)
                return try await CareLinkAPI(credential: credential).latestSnapshot()
            } catch CareLinkAPIError.authenticationRequired {
                status = .sessionExpired
                throw CareLinkAPIError.authenticationRequired
            }
        }
    }

    private func refresh(credential: CareLinkCredential) async throws -> CareLinkCredential {
        status = .verifying
        do {
            let refreshed = try await CareLinkAPI.reauthenticate(credential: credential)
            try tokenStore.save(refreshed)
            status = .connected
            lastError = nil
            return refreshed
        } catch CareLinkAPIError.authenticationRequired {
            status = .sessionExpired
            throw CareLinkAPIError.authenticationRequired
        } catch {
            status = .connected
            throw error
        }
    }

    private static func shouldRefresh(token: String, now: Date = Date()) -> Bool {
        let parts = token.split(separator: ".")
        guard parts.count > 1 else { return true }
        var encoded = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        encoded.append(String(repeating: "=", count: (4 - encoded.count % 4) % 4))
        guard let data = Data(base64Encoded: encoded),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let expiration = (payload["exp"] as? NSNumber)?.doubleValue else { return true }
        return expiration - now.timeIntervalSince1970 < 5 * 60
    }

    private func verify(credential: CareLinkCredential) async throws {
        guard let url = URL(string: "https://carelink.minimed.eu/patient/users/me") else {
            throw CareLinkSessionError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue(credential.cookieHeader, forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw CareLinkAPIError.authenticationRequired
        }
        guard (200..<300).contains(http.statusCode) else { throw CareLinkAPIError.http(http.statusCode) }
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
