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

/// Readings stored two hours late by builds before 23 October 2026 (see `GlucoseTimeRepair`).
@MainActor
final class GlucoseTimeRepairTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)
    private let twoHours: (Date) -> TimeInterval = { _ in 7200 }

    /// Glucose falling 1 mg/dL a minute, so a reading two hours late is 120 mg/dL off.
    private func glucose(at date: Date) -> Int { 300 - Int(date.timeIntervalSince(start) / 60) }

    private func sample(_ seconds: TimeInterval, glucose value: Int? = nil) -> StoredGlucoseSample {
        let date = start.addingTimeInterval(seconds)
        return StoredGlucoseSample(timestamp: date, glucose: value ?? glucose(at: date))
    }

    /// The Dashboard series as it was stored: the sensor's own seconds, two hours late.
    private func lateSeries(minutes: StrideThrough<Int>) -> [StoredGlucoseSample] {
        minutes.map { sample(TimeInterval($0 * 60 + 14), glucose: glucose(at: start.addingTimeInterval(TimeInterval($0 * 60 + 14) - 7200))) }
    }

    func testLateSeriesTheWatchContradictsIsMovedBackAndNothingIsLost() {
        let live = stride(from: 0, through: 90, by: 5).map { sample(TimeInterval($0 * 60)) }
        let watch = Array(live.prefix(7))
        let late = lateSeries(minutes: stride(from: 0, through: 90, by: 5))

        let repaired = GlucoseTimeRepair.repaired(live + late, watch: watch, offset: twoHours)

        XCTAssertEqual(repaired.count, live.count + late.count)
        XCTAssertTrue(live.allSatisfy(repaired.contains), "The series the watch received stays where it is")
        XCTAssertEqual(
            repaired.filter { !live.contains($0) },
            late.map { StoredGlucoseSample(timestamp: $0.timestamp.addingTimeInterval(-7200), glucose: $0.glucose) }
        )
        // No two readings a few minutes apart tens of mg/dL from each other.
        for (earlier, later) in zip(repaired, repaired.dropFirst()) where later.timestamp.timeIntervalSince(earlier.timestamp) <= 5 * 60 {
            XCTAssertLessThanOrEqual(abs(later.glucose - earlier.glucose), 5)
        }
        XCTAssertEqual(GlucoseTimeRepair.repaired(repaired, watch: watch, offset: twoHours), repaired, "A second pass moves nothing")
    }

    /// A long session shows the series two hours earlier agreeing with the watch: it is moved.
    /// One the watch contradicts there too has another cause and is left alone.
    func testSeriesIsNotMovedWhereTheWatchContradictsItToo() {
        let watch = stride(from: 0, through: 180, by: 5).map { sample(TimeInterval($0 * 60)) }
        let late = lateSeries(minutes: stride(from: 120, through: 180, by: 5))
        XCTAssertFalse(GlucoseTimeRepair.repaired(late, watch: watch, offset: twoHours).contains(late[0]))

        let other = stride(from: 120, through: 180, by: 5).map { sample(TimeInterval($0 * 60 + 14), glucose: 400) }
        XCTAssertEqual(GlucoseTimeRepair.repaired(other, watch: watch, offset: twoHours), other)
    }

    func testReadingsWithoutEnoughEvidenceStayWhereTheyAre() {
        let late = lateSeries(minutes: stride(from: 0, through: 60, by: 5))
        // Fewer than three watch readings near the series.
        XCTAssertEqual(GlucoseTimeRepair.repaired(late, watch: [sample(0)], offset: twoHours), late)
        XCTAssertEqual(GlucoseTimeRepair.repaired(late, watch: [], offset: twoHours), late)
        // A phone on UTC never stored them late.
        let watch = stride(from: 0, through: 30, by: 5).map { sample(TimeInterval($0 * 60)) }
        XCTAssertEqual(GlucoseTimeRepair.repaired(late, watch: watch, offset: { _ in 0 }), late)
        // The good series alone, glucose dropping fast, the watch's first reading taken before the
        // session started (so not stored with it): nothing to repair.
        let good = stride(from: 5, through: 60, by: 5).map { sample(TimeInterval($0 * 60), glucose: 250 - $0 * 3) }
        XCTAssertEqual(GlucoseTimeRepair.repaired(good, watch: [sample(0, glucose: 250)], offset: twoHours), good)
        // Fast changes the watch saw itself are not a late series.
        XCTAssertEqual(GlucoseTimeRepair.repaired(good, watch: Array(good.prefix(4)), offset: twoHours), good)
    }

    /// An export from an older build brings a session's late readings: the import puts them back.
    func testImportingAnOldExportRepairsTheSession() throws {
        // Older than the 30-day cache, so the session's glucose lives only in its archive.
        let begin = Int(Date().timeIntervalSince1970) / 300 * 300 - 40 * 24 * 3600
        let offset = TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(begin)))
        try XCTSkipIf(offset == 0, "On UTC nothing was ever stored late")
        func value(_ time: Int) -> Int { 300 - (time - begin) / 60 }
        let log = ActivityLog()
        for minute in 0...40 {
            let time = begin + minute * 60
            let readingTime = time / 300 * 300
            log.append(payload: [
                "ts": time, "start": begin, "state": minute == 40 ? 3 : 1,
                "elapsed": minute * 60_000, "sport": 1, "hr": 120
            ], glucoseReading: try GlucoseReading(
                glucose: value(readingTime), unit: .mgdl, trend: .flat,
                sourceTimestamp: Date(timeIntervalSince1970: TimeInterval(readingTime)),
                receivedTimestamp: Date(timeIntervalSince1970: TimeInterval(time)), status: .ok
            ), careLinkMetrics: nil)
        }
        let summary = try XCTUnwrap(log.summaries.first { Int($0.startedAt.timeIntervalSince1970) == begin })
        defer { log.delete(summary) }
        let live = stride(from: 0, through: 100, by: 5).map { begin + $0 * 60 }
        let late = live.dropLast().map { $0 + 14 }
        let json = { (time: Int, glucose: Int) in
            #"{"timestamp": "\#(ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: TimeInterval(time))))", "glucose": \#(glucose)}"#
        }
        let export = """
        {"version": 5, "activitySamples": [], "sessions": [], "interventions": [],
         "glucoseSamples": [\((live.map { json($0, value($0)) } + late.map { json($0, value($0 - offset)) }).joined(separator: ","))]}
        """

        _ = try log.importExport(Data(export.utf8))

        let during = log.glucoseDuring(summary)
        XCTAssertFalse(during.isEmpty)
        for reading in during {
            XCTAssertLessThanOrEqual(abs(reading.glucose - value(Int(reading.timestamp.timeIntervalSince1970))), 5)
        }
        let exported = Set(log.exportSnapshot().glucoseSamples.map { Int($0.timestamp.timeIntervalSince1970) })
        XCTAssertTrue(late.allSatisfy { exported.contains($0 - offset) }, "Late readings are exported at their own time")
        // The series moves onto its own earlier slots: the one at the far end is left empty.
        XCTAssertFalse(exported.contains(offset > 0 ? late.last! : late.first!))
    }
}
