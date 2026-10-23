import Foundation
import Security

/// CareLink through CareLink Connect only: Medtronic's own sign-in page (OAuth) and a refresh
/// token that renews itself in the background. The patient web session was removed: its silent
/// renewal failed in the background (seen 21 Oct) and it needed the password stored here.
@MainActor
final class CareLinkSession: ObservableObject {
    enum Status: Equatable {
        case disconnected, authenticating, verifying, connected, sessionExpired

        var description: String {
            switch self {
            case .disconnected: L10n.t("No connectat", "No conectado", "Not connected")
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

    private let connect = CareLinkConnectClient()

    init() {
        Self.removeWebSessionLeftovers()
        // A refresh token needs no network check to be usable.
        status = connect.hasCredential ? .connected : .disconnected
    }

    func completeConnectSignIn(
        code: String,
        pkce: CareLinkPKCE,
        configuration: CareLinkConnectConfiguration
    ) async -> Bool {
        status = .verifying
        do {
            try await connect.signIn(code: code, pkce: pkce, configuration: configuration)
            connectRefusals = 0
            status = .connected
            lastError = nil
            return true
        } catch {
            status = .disconnected
            lastError = L10n.t(
                "CareLink Connect no ha acceptat aquest compte.",
                "CareLink Connect no ha aceptado esta cuenta.",
                "CareLink Connect did not accept this account."
            )
            return false
        }
    }

    func restore() async {
        status = connect.hasCredential ? .connected : .disconnected
    }

    func beginLogin() {
        lastError = nil
        status = .authenticating
    }

    func disconnect() {
        Task { await connect.disconnect() }
        status = .disconnected
        lastError = nil
    }

    func latestSnapshot() async throws -> CareLinkSnapshot {
        guard connect.hasCredential else {
            status = .disconnected
            throw CareLinkAPIError.authenticationRequired
        }
        do {
            let payload = try await connect.latestPayload()
            let snapshot = try CareLinkAPI.snapshot(from: payload, now: Date())
            connectRefusals = 0
            status = .connected
            lastError = nil
            return snapshot
        } catch CareLinkAPIError.authenticationRequired {
            // Connect renews itself: one refused request (a server glitch) must not stop every
            // later refresh. Three in a row mean the access is gone, so ask to sign in again.
            connectRefusals += 1
            status = connect.hasCredential && connectRefusals < 3 ? .connected : .sessionExpired
            throw CareLinkAPIError.authenticationRequired
        }
    }

    /// CareLink Connect only returns the last 24 hours: older glucose cannot be recovered here.
    func glucoseHistory(from start: Date, to end: Date) async throws -> [GlucoseSample] {
        try await latestSnapshot().history
    }

    /// Versions up to build 19 kept a patient web token and, optionally, the CareLink password in
    /// the Keychain. Neither is used any more: delete them.
    private static func removeWebSessionLeftovers() {
        let key = "carelink.webSessionRemoved"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for (service, account) in [("com.katibu.glycosport.carelink", "eu-access-token"),
                                   ("com.katibu.glycosport.carelink.login", "patient-login")] {
            SecItemDelete([
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account
            ] as CFDictionary)
        }
        UserDefaults.standard.removeObject(forKey: "carelink.connection.prefersConnect")
        UserDefaults.standard.set(true, forKey: key)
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
}
