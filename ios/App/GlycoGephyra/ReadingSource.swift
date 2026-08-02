import Foundation

protocol ReadingSource: Sendable {
    var displayName: String { get }
    func latestReading() async throws -> GlucoseReading
}

struct MockReadingSource: ReadingSource {
    let displayName = "Dades fictícies"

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

