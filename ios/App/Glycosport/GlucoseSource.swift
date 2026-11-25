import Foundation

/// Where readings come from. CareLink Connect is the only source today; another one (LibreLinkUp,
/// Dexcom Share, Nightscout) is one more conformer, and the sync, the sessions and the watch do not
/// change. Every reading keeps the sensor's own time (`GlucoseReading.sourceTimestamp`), never the
/// time the phone received it, so a late source shows as old, not as current.
@MainActor
protocol GlucoseSource: AnyObject {
    var status: ConnectionStatus { get }
    func restore() async
    func latestSnapshot() async throws -> GlucoseSnapshot
    /// Readings between two dates, as far back as the source keeps them.
    func glucoseHistory(from start: Date, to end: Date) async throws -> [GlucoseSample]
}

enum ConnectionStatus: Equatable {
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

struct GlucoseSample: Equatable, Sendable {
    let timestamp: Date
    let glucose: Int
}

struct GlucoseSnapshot: Sendable {
    let reading: GlucoseReading
    let history: [GlucoseSample]
    let metrics: CareLinkMetrics
}

enum GlucoseSourceError: Error, Equatable {
    case authenticationRequired, unavailable, invalidResponse
    case invalidReading(String)
    /// CareLink's latest reading is this far in the future: the pump's clock is ahead of the
    /// phone's (summer time not changed on the pump, a trip). Nothing is shown or stored.
    case pumpClockAhead(minutes: Int)
    /// The source answered normally but holds no sensor value: a sensor change or warm-up, or the
    /// pump disconnected from MiniMed Mobile (seen 23 Oct after a sensor change).
    case noSensorReading
    case http(Int)
}
