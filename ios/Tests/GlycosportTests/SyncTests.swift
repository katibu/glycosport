import XCTest
@testable import Glycosport

final class SyncTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testGlanceAndDataFieldRequestsAreBothAnsweredToTheWatch() {
        XCTAssertTrue(SyncTrigger.glanceRequest.isWatchRequest)
        XCTAssertTrue(SyncTrigger.garminRequest.isWatchRequest)
        XCTAssertFalse(SyncTrigger.appActive.isWatchRequest)
        XCTAssertEqual(SyncTrigger(rawValue: "glanceRequest"), .glanceRequest)
    }

    func testNextSyncWaitsForTheNextExpectedUpload() {
        // Uploaded 2 min ago: next upload in 3 min, polled 45 s after it.
        let delay = SyncSchedule.nextDelay(lastUpload: now.addingTimeInterval(-120), now: now, consecutiveFailures: 0)
        XCTAssertEqual(delay, 3 * 60 + 45, accuracy: 0.5)
    }

    func testNextSyncRealignsAfterMissedUploadsAndStaysBounded() {
        let delay = SyncSchedule.nextDelay(lastUpload: now.addingTimeInterval(-47 * 60), now: now, consecutiveFailures: 0)
        XCTAssertGreaterThanOrEqual(delay, 60)
        XCTAssertLessThanOrEqual(delay, 5 * 60)
        XCTAssertEqual(SyncSchedule.nextDelay(lastUpload: nil, now: now, consecutiveFailures: 0), 5 * 60)
    }

    func testFailuresBackOffUpToFiveMinutes() {
        XCTAssertEqual(SyncSchedule.nextDelay(lastUpload: now, now: now, consecutiveFailures: 1), 60)
        XCTAssertEqual(SyncSchedule.nextDelay(lastUpload: now, now: now, consecutiveFailures: 2), 120)
        XCTAssertEqual(SyncSchedule.nextDelay(lastUpload: now, now: now, consecutiveFailures: 6), 300)
    }

    func testSummaryReportsBackgroundSuccessAndLongestGap() {
        func event(_ minutes: Double, _ outcome: SyncOutcome, background: Bool = false) -> SyncEvent {
            SyncEvent(
                date: now.addingTimeInterval(minutes * 60), trigger: background ? .backgroundTask : .foreground,
                inBackground: background, outcome: outcome, readingAgeSeconds: 120,
                latencyMilliseconds: 500, sentToGarmin: false
            )
        }
        let summary = SyncSummary(events: [
            event(0, .newReading),
            event(5, .failed),
            event(25, .newReading, background: true),
            event(40, .offline, background: true)
        ])
        XCTAssertEqual(summary.total, 4)
        XCTAssertEqual(summary.background, 2)
        XCTAssertEqual(summary.backgroundSucceeded, 1)
        XCTAssertEqual(summary.longestGapSeconds, 25 * 60)
        XCTAssertEqual(summary.medianReadingAgeSeconds, 120)
    }

    func testNotesAreNeitherSuccessesNorGapBreakers() {
        func event(_ minutes: Double, _ outcome: SyncOutcome) -> SyncEvent {
            SyncEvent(
                date: now.addingTimeInterval(minutes * 60), trigger: .garminRequest,
                inBackground: true, outcome: outcome, readingAgeSeconds: nil,
                latencyMilliseconds: nil, sentToGarmin: false
            )
        }
        // A Garmin answer logged 10 min after a reading must not shorten the 25 min gap.
        let summary = SyncSummary(events: [event(0, .newReading), event(10, .note), event(25, .newReading)])
        XCTAssertEqual(summary.backgroundSucceeded, 2)
        XCTAssertEqual(summary.longestGapSeconds, 25 * 60)
    }

    @MainActor
    func testLogIsBoundedAndPersisted() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sync-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let log = SyncLog(url: url)
        for index in 0..<(SyncLog.capacity + 5) {
            log.append(SyncEvent(
                date: now.addingTimeInterval(Double(index)), trigger: .foreground, inBackground: false,
                outcome: .unchanged, readingAgeSeconds: nil, latencyMilliseconds: nil, sentToGarmin: false
            ))
        }
        XCTAssertEqual(log.events.count, SyncLog.capacity)
        XCTAssertEqual(SyncLog(url: url).events.count, SyncLog.capacity)
        XCTAssertFalse(log.csv.contains("sg"), "The export holds timing only")
    }
}

final class CareLinkAuthTraceTests: XCTestCase {
    func testTraceMasksLongNumbersAndExpires() {
        let trace = CareLinkAuthTrace()
        let url = URL(string: "https://carelink.minimed.eu/patient/12345678/data")!
        trace.record("dades \(CareLinkAuthTrace.endpoint(url)) HTTP 403")

        XCTAssertEqual(trace.latest(), "dades carelink.minimed.eu/patient/…/data HTTP 403")
        XCTAssertNil(trace.latest(now: Date().addingTimeInterval(300)))
    }

    func testTokenTimeLeftIsDescribedWithoutTheToken() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let payload = try JSONSerialization.data(withJSONObject: ["exp": now.addingTimeInterval(-15 * 60).timeIntervalSince1970])
        let token = "h.\(CareLinkPKCE.base64URL(payload)).s"
        XCTAssertEqual(CareLinkPatientToken.remainingDescription(token, now: now), "token caducat fa 15 min")
    }

    func testOldLogsWithoutDetailStillDecode() throws {
        let json = #"[{"date":0,"trigger":"foreground","inBackground":false,"outcome":"unchanged","sentToGarmin":false}]"#
        let events = try JSONDecoder().decode([SyncEvent].self, from: Data(json.utf8))
        XCTAssertNil(events.first?.detail)
    }
}
