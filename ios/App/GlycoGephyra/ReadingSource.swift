import Foundation

protocol ReadingSource: Sendable {
    var displayName: String { get }
    func latestReading() async throws -> GlucoseReading
}

struct MockReadingSource: ReadingSource {
    var displayName: String { L10n.t("Dades fictícies", "Datos ficticios", "Sample data") }

    func latestReading() async throws -> GlucoseReading {
        let now = Date()
        return try GlucoseReading(
            glucose: 112,
            unit: .mgdl,
            trend: .downRight,
            sourceTimestamp: now,
            receivedTimestamp: now,
            status: .ok
        )
    }
}
