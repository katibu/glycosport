import XCTest
@testable import Glycosport

final class SyncTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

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
