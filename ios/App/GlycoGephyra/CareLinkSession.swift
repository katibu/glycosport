import Foundation
import Security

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
        guard let token = tokenStore.read() else {
            status = .disconnected
            return
        }
        status = .checking
        do {
            try await verify(token: token)
            status = .connected
            lastError = nil
        } catch CareLinkAPIError.authenticationRequired {
            status = .sessionExpired
            lastError = "La sessió de CareLink ha caducat. Torna a identificar-te."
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

    func accept(token: String) async -> Bool {
        status = .verifying
        do {
            try await verify(token: token)
            try tokenStore.save(token)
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
        guard var token = tokenStore.read() else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        do {
            if Self.shouldRefresh(token: token) {
                token = try await refresh(token: token)
            }
            return try await CareLinkAPI(token: token).latestSnapshot()
        } catch CareLinkAPIError.authenticationRequired {
            do {
                token = try await refresh(token: token)
                return try await CareLinkAPI(token: token).latestSnapshot()
            } catch CareLinkAPIError.authenticationRequired {
                status = .sessionExpired
                throw CareLinkAPIError.authenticationRequired
            }
        }
    }

    private func refresh(token: String) async throws -> String {
        status = .verifying
        do {
            let refreshed = try await CareLinkAPI.reauthenticate(token: token)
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
        return String(data: data, encoding: .utf8)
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
