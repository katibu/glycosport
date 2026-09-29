import XCTest
@testable import Glycosport

@MainActor
final class SessionImportTests: XCTestCase {
    /// An export from an earlier build: no interventions and no HRV fields.
    func testOlderExportsWithoutInterventionsStillDecode() throws {
        let json = """
        {"version": 3,
         "activitySamples": [{"timestamp": "2026-09-20T08:00:00Z", "timerState": 1, "elapsedMilliseconds": 0}],
         "glucoseSamples": [{"timestamp": "2026-09-20T08:00:00Z", "glucose": 120}],
         "sessions": [{"name": "Cursa", "startedAt": "2026-09-20T08:00:00Z",
                       "endedAt": "2026-09-20T08:45:00Z", "durationMinutes": 45}]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let export = try decoder.decode(ImportedActivityExport.self, from: Data(json.utf8))
        XCTAssertEqual(export.activitySamples?.count, 1)
        XCTAssertEqual(export.sessions?.first?.durationMinutes, 45)
        XCTAssertNil(export.interventions)
    }

    /// Export a session, import it into the same log: nothing is duplicated.
    func testReimportingAnExportAddsNothingTwice() throws {
        let log = ActivityLog()
        let start = Int(Date().timeIntervalSince1970) - 3 * 24 * 3600
        for minute in 0...30 {
            log.append(payload: [
                "ts": start + minute * 60, "start": start, "state": minute == 30 ? 3 : 1,
                "elapsed": minute * 60_000, "sport": 1, "hr": 120 + minute
            ], glucoseReading: nil, careLinkMetrics: nil)
        }
        let summary = try XCTUnwrap(log.summaries.first { Int($0.startedAt.timeIntervalSince1970) == start })
        log.rename(summary, to: "Prova importació")
        defer { log.delete(summary) }

        let exported = log.jsonData()
        let sessionsBefore = log.summaries.count
        let samplesBefore = log.samples.count
        let result = try log.importExport(exported)

        XCTAssertEqual(result.newSessions, 0)
        XCTAssertEqual(result.newInterventions, 0)
        XCTAssertEqual(log.summaries.count, sessionsBefore)
        XCTAssertEqual(log.samples.count, samplesBefore)
        XCTAssertEqual(log.summaries.first { $0.startedAt == summary.startedAt }?.activityName, "Prova importació")

        // Deleted here (like a fresh install): the export brings it back, name included.
        log.delete(summary)
        XCTAssertNil(log.summaries.first { $0.startedAt == summary.startedAt })
        let restored = try log.importExport(exported)
        XCTAssertEqual(restored.newSessions, 1)
        XCTAssertEqual(log.summaries.first { $0.startedAt == summary.startedAt }?.activityName, "Prova importació")
    }

    /// The CSV export alone brings a deleted session back, with its name and CH entry.
    func testCSVExportRestoresSessionNameAndEntries() throws {
        let log = ActivityLog()
        let start = Int(Date().timeIntervalSince1970) - 4 * 24 * 3600
        for minute in 0...30 {
            log.append(payload: [
                "ts": start + minute * 60, "start": start, "state": minute == 30 ? 3 : 1,
                "elapsed": minute * 60_000, "sport": 1, "hr": 120 + minute
            ], glucoseReading: nil, careLinkMetrics: nil)
        }
        let summary = try XCTUnwrap(log.summaries.first { Int($0.startedAt.timeIntervalSince1970) == start })
        log.rename(summary, to: "Sortida, \"llarga\"")
        log.addIntervention(to: summary, at: summary.startedAt.addingTimeInterval(600), kind: .carbohydrates, amount: 20)
        let csv = log.csv()
        let samplesBefore = log.samples(for: summary).count
        log.delete(summary)
        defer { if let s = log.summaries.first(where: { $0.startedAt == summary.startedAt }) { log.delete(s) } }

        let result = try log.importCSV(csv)
        XCTAssertEqual(result.newSessions, 1)
        XCTAssertEqual(result.newInterventions, 1)
        let restored = try XCTUnwrap(log.summaries.first { $0.startedAt == summary.startedAt })
        XCTAssertEqual(restored.activityName, "Sortida, \"llarga\"")
        XCTAssertEqual(log.samples(for: restored).count, samplesBefore)
        XCTAssertEqual(log.interventions(for: restored).first?.amount, 20)

        let again = try log.importCSV(csv)
        XCTAssertEqual(again.newSessions, 0)
        XCTAssertEqual(again.newInterventions, 0, "Entries without an id are matched by time, kind and amount")
    }

    func testCSVParserHandlesQuotesAndCommas() {
        XCTAssertEqual(ActivityCSVImport.parse("a,\"b, c\",\"d \"\"e\"\"\"\n1,2,3"), [["a", "b, c", "d \"e\""], ["1", "2", "3"]])
    }

    func testRejectsFilesThatAreNotAnExport() {
        XCTAssertThrowsError(try ActivityLog().importExport(Data("not json".utf8)))
        XCTAssertThrowsError(try ActivityLog().importCSV("name,value\n1,2"))
    }
}
