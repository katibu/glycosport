import XCTest
@testable import Glycosport

@MainActor
final class SessionImportTests: XCTestCase {
    /// A store file that cannot be decoded is moved aside, never left to be overwritten.
    func testUnreadableStoreFileIsMovedAsideNotLost() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("glycosport-session-interventions-v1.json")
        try Data("not json".utf8).write(to: file)

        XCTAssertNil(ActivityLog.loadStored([SessionIntervention].self, from: file))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(kept.count, 1)
        XCTAssertTrue(kept[0].contains("unreadable"))
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent(kept[0])), Data("not json".utf8))
        // A missing file is simply empty: nothing to move.
        XCTAssertNil(ActivityLog.loadStored([SessionIntervention].self, from: file))
    }

    /// A store file that exists but cannot be read now (locked before the first unlock, no
    /// permission) stays in place and is never written over.
    func testLockedStoreFileIsLeftInPlaceAndNotOverwritten() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: folder.appendingPathComponent("s.json").path)
            try? FileManager.default.removeItem(at: folder)
        }
        let file = folder.appendingPathComponent("s.json")
        try Data("[]".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)

        XCTAssertNil(ActivityLog.loadStored([SessionIntervention].self, from: file))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["s.json"])
        ActivityLog.save([SessionIntervention](), to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        XCTAssertEqual(try Data(contentsOf: file), Data("[]".utf8))
    }

    /// A file with the same entry twice, or an entry without a real amount, adds one clean entry.
    func testImportKeepsEachEntryOnceAndOnlyRealAmounts() throws {
        let log = ActivityLog()
        let start = Int(Date().timeIntervalSince1970) - 4 * 24 * 3600
        for minute in 0...20 {
            log.append(payload: [
                "ts": start + minute * 60, "start": start, "state": minute == 20 ? 3 : 1,
                "elapsed": minute * 60_000, "sport": 1, "hr": 120
            ], glucoseReading: nil, careLinkMetrics: nil)
        }
        let summary = try XCTUnwrap(log.summaries.first { Int($0.startedAt.timeIntervalSince1970) == start })
        defer { log.delete(summary) }
        let iso = { (offset: Int) in ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: TimeInterval(start + offset))) }
        let entry = { (id: String, amount: String) in
            #"{"id": "\#(id)", "sessionStart": "\#(iso(0))", "timestamp": "\#(iso(600))", "kind": "carbohydrates", "amount": \#(amount), "source": "manual"}"#
        }
        let json = """
        {"version": 5, "activitySamples": [], "glucoseSamples": [], "sessions": [],
         "interventions": [\(entry("A1B2C3D4-0000-4000-8000-000000000001", "20")),
                           \(entry("A1B2C3D4-0000-4000-8000-000000000001", "20")),
                           \(entry("A1B2C3D4-0000-4000-8000-000000000002", "0"))]}
        """
        let result = try log.importExport(Data(json.utf8))
        XCTAssertEqual(result.newInterventions, 1)
        XCTAssertEqual(log.interventions.filter { $0.id.uuidString.hasPrefix("A1B2C3D4") }.count, 1)
    }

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
        let export = try decoder.decode(ActivityExport.self, from: Data(json.utf8))
        XCTAssertEqual(export.activitySamples.count, 1)
        XCTAssertEqual(export.sessions.first?.durationMinutes, 45)
        XCTAssertTrue(export.interventions.isEmpty)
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

    func testRejectsFilesThatAreNotAnExport() {
        XCTAssertThrowsError(try ActivityLog().importExport(Data("not json".utf8)))
    }
}
