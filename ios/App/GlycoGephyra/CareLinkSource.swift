import Foundation

/// Límit arquitectònic per a CareLink. No implementa login ni xarxa encara.
/// Les credencials futures s'han de mantenir al Keychain i mai al Garmin.
struct CareLinkSource: ReadingSource {
    let displayName = "CareLink"

    func latestReading() async throws -> GlucoseReading {
        throw CareLinkError.notConfigured
    }

    enum CareLinkError: Error {
        case notConfigured
        case authenticationRequired
        case unavailable
        case invalidResponse
    }
}

