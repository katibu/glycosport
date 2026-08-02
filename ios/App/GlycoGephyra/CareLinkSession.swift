import Foundation
import Security

@MainActor
final class CareLinkSession: ObservableObject {
    enum Status: Equatable {
        case disconnected, authenticating, verifying, connected

        var description: String {
            switch self {
            case .disconnected: "No connectat"
            case .authenticating: "Autenticant"
            case .verifying: "Verificant"
            case .connected: "Connectat"
            }
        }
    }

    @Published private(set) var status: Status = .disconnected
    @Published private(set) var lastError: String?
    @Published var showsLogin = false

    private let tokenStore = CareLinkTokenStore()

    init() {
        if tokenStore.read() != nil {
            status = .connected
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
        guard let token = tokenStore.read() else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        do {
            return try await CareLinkAPI(token: token).latestReading()
        } catch CareLinkAPIError.authenticationRequired {
            tokenStore.delete()
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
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
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CareLinkSessionError.authenticationFailed
        }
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
