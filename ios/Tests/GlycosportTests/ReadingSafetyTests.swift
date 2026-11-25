import XCTest
@testable import Glycosport

/// Rules that decide whether a value may be shown as current glucose.
final class ReadingSafetyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func parse(_ payload: [String: Any]) throws -> GlucoseReading {
        try CareLinkReadingParser.parse(JSONSerialization.data(withJSONObject: payload), receivedAt: now)
    }

    private func lastSG(_ sg: Double, secondsAgo: TimeInterval) -> [String: Any] {
        ["sg": sg, "datetime": Int(now.addingTimeInterval(-secondsAgo).timeIntervalSince1970)]
    }

    func testFreshnessPolicyBoundaries() {
        let policy = FreshnessPolicy.standard
        func classify(_ age: TimeInterval) -> ReadingFreshness {
            policy.classify(sourceTimestamp: now.addingTimeInterval(-age), now: now)
        }
        XCTAssertEqual(classify(10 * 60), .recent)
        XCTAssertEqual(classify(10 * 60 + 1), .delayed)
        XCTAssertEqual(classify(15 * 60), .delayed)
        XCTAssertEqual(classify(15 * 60 + 1), .stale)
        XCTAssertEqual(classify(-60), .recent, "Small clock skew is tolerated")
        XCTAssertEqual(classify(-3 * 60), .invalid)
        XCTAssertTrue(policy.isDisplayable(sourceTimestamp: now.addingTimeInterval(-14 * 60), now: now))
        XCTAssertFalse(policy.isDisplayable(sourceTimestamp: now.addingTimeInterval(-16 * 60), now: now))
    }

    func testFutureReadingIsRejectedInsteadOfShownAsFresh() {
        // A clock that drifts a few minutes: refused, with offsets only in the diagnostic.
        XCTAssertThrowsError(try parse(["lastSG": lastSG(140, secondsAgo: -10 * 60)])) { error in
            guard case GlucoseSourceError.invalidReading(let diagnostic) = error else {
                return XCTFail("Unexpected error \(error)")
            }
            XCTAssertTrue(diagnostic.contains("respecteIPhone=600s"))
            XCTAssertFalse(diagnostic.contains("140"))
        }
    }

    /// Half an hour or more ahead is the pump's clock set to another time: said as such.
    func testPumpClockAheadIsToldInHalfHours() {
        func error(secondsAhead: TimeInterval) -> GlucoseSourceError? {
            var thrown: Error?
            XCTAssertThrowsError(try parse(["lastSG": lastSG(140, secondsAgo: -secondsAhead)])) { thrown = $0 }
            return thrown as? GlucoseSourceError
        }
        // The real case: a pump two hours ahead, its reading 93 s old.
        XCTAssertEqual(error(secondsAhead: 7107), .pumpClockAhead(minutes: 120))
        // Summer time not changed on the pump, the reading nine minutes old.
        XCTAssertEqual(error(secondsAhead: 3600 - 9 * 60), .pumpClockAhead(minutes: 60))
        XCTAssertEqual(error(secondsAhead: 30 * 60), .pumpClockAhead(minutes: 30))
    }

    /// The warning goes out once per session, with a fresh detection and the watch recording.
    func testPumpClockNoticeIsOncePerRecordingSession() {
        func due(detected: TimeInterval?, sample: TimeInterval?, notified: Int? = nil) -> Bool {
            AppModel.pumpClockNoticeIsDue(
                detectedAt: detected.map { now.addingTimeInterval(-$0) },
                session: sample.map { (start: 42, at: now.addingTimeInterval(-$0)) },
                notifiedSession: notified, now: now
            )
        }
        XCTAssertTrue(due(detected: 60, sample: 30))
        XCTAssertFalse(due(detected: 60, sample: 30, notified: 42), "Already told for this session")
        XCTAssertTrue(due(detected: 60, sample: 30, notified: 7), "A new session is told again")
        XCTAssertFalse(due(detected: nil, sample: 30), "The clocks agree")
        XCTAssertFalse(due(detected: 60, sample: nil), "No session being recorded")
        XCTAssertFalse(due(detected: 11 * 60, sample: 30), "An old detection may have been put right since")
        XCTAssertFalse(due(detected: 60, sample: 11 * 60), "The session ended a while ago")
        XCTAssertTrue(AppModel.pumpClockMessage(minutesAhead: 60).contains("1 h"))
        XCTAssertTrue(AppModel.pumpClockMessage(minutesAhead: 90).contains("90 min"))
    }

    func testReadingNewerThanCareLinkUploadIsRejected() {
        let payload: [String: Any] = [
            "lastSG": lastSG(140, secondsAgo: 60),
            "lastMedicalDeviceDataUpdateServerTime": Int(now.addingTimeInterval(-40 * 60).timeIntervalSince1970 * 1000)
        ]
        XCTAssertThrowsError(try parse(payload))
    }

    func testSmallClockSkewIsClampedToReception() throws {
        let reading = try parse(["lastSG": lastSG(140, secondsAgo: -60)])
        XCTAssertEqual(reading.sourceTimestamp, now)
        XCTAssertEqual(reading.status, .ok)
    }

    func testStatusFollowsTheSharedPolicy() throws {
        XCTAssertEqual(try parse(["lastSG": lastSG(140, secondsAgo: 5 * 60)]).status, .ok)
        XCTAssertEqual(try parse(["lastSG": lastSG(140, secondsAgo: 12 * 60)]).status, .delayed)
    }

    func testGlucoseIsStoredInMgdlWhateverTheDisplayUnit() throws {
        let mgdl = try parse(["lastSG": lastSG(112, secondsAgo: 60), "bgUnits": "MMOL_L"])
        XCTAssertEqual(mgdl.glucose, 112)
        XCTAssertEqual(mgdl.unit, .mmol)
        XCTAssertEqual(mgdl.displayValue, "6.2")
        XCTAssertEqual(mgdl.unitLabel, "mmol/L")

        let mmol = try parse(["lastSG": lastSG(6.2, secondsAgo: 60), "bgUnits": "MMOL_L"])
        XCTAssertEqual(mmol.glucose, 112, "A mmol/L value is converted, never labelled as mg/dL")
    }

    func testMgdlDisplayIsAnInteger() {
        XCTAssertEqual(GlucoseReading.displayValue(mgdl: 98, unit: .mgdl), "98")
    }
}

/// CareLink text timestamps are the pump's local wall clock labelled as UTC.
final class PumpClockTests: XCTestCase {
    private let madrid = TimeZone(identifier: "Europe/Madrid")!
    private let utc = ISO8601DateFormatter()

    private func parse(_ payload: [String: Any], receivedAt: Date) throws -> GlucoseReading {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try CareLinkReadingParser.$pumpTimeZone.withValue(madrid) {
            try CareLinkReadingParser.parse(data, receivedAt: receivedAt)
        }
    }

    func testSummerReadingLabelledUTCIsReadAsSpanishLocalTime() throws {
        // Real case: taken at 16:30 CEST (14:30Z), sent as "16:30Z".
        let receivedAt = utc.date(from: "2026-07-01T14:31:30Z")!
        let reading = try parse([
            "lastSG": ["sg": 140, "datetime": "2026-07-01T16:30:00.000Z"],
            "lastMedicalDeviceDataUpdateServerTime": Int(utc.date(from: "2026-07-01T14:31:00Z")!.timeIntervalSince1970 * 1000)
        ], receivedAt: receivedAt)

        XCTAssertEqual(reading.sourceTimestamp, utc.date(from: "2026-07-01T14:30:00Z"))
        XCTAssertEqual(reading.status, .ok)
    }

    func testWinterOffsetIsOneHour() {
        XCTAssertEqual(
            CareLinkReadingParser.pumpClockDate("2026-01-15T09:00:00Z", timeZone: madrid),
            utc.date(from: "2026-01-15T08:00:00Z")
        )
    }

    /// 25 October 2026: 02:00-02:59 happens twice in Madrid (00:xxZ, then 01:xxZ).
    func testRepeatedHourDefaultsToTheEarlierInstant() {
        XCTAssertEqual(
            CareLinkReadingParser.pumpClockDate("2026-10-25T02:30:00Z", timeZone: madrid),
            utc.date(from: "2026-10-25T00:30:00Z")
        )
    }

    func testRepeatedHourLiveReadingNeverLooksFresher() throws {
        // 02:30 can be 00:30Z or 01:30Z. Even when CareLink's upload is at 01:31Z the reading
        // may be the first one with the sensor lost since: it must not be shown as 1 min old.
        let upload = utc.date(from: "2026-10-25T01:31:00Z")!
        let reading = try parse([
            "lastSG": ["sg": 120, "datetime": "2026-10-25T02:30:00.000Z"],
            "lastMedicalDeviceDataUpdateServerTime": Int(upload.timeIntervalSince1970 * 1000)
        ], receivedAt: upload.addingTimeInterval(60))
        XCTAssertEqual(reading.sourceTimestamp, utc.date(from: "2026-10-25T00:30:00Z"))
    }

    func testRepeatedHourNewestFirstListIsLeftAlone() throws {
        let times = ["2026-10-25T03:00:00", "2026-10-25T02:55:00", "2026-10-25T02:30:00"]
        let payload: [String: Any] = ["sgs": times.enumerated().map { ["sg": 100 + $0.offset, "datetime": $0.element + ".000Z"] }]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let samples = CareLinkReadingParser.$pumpTimeZone.withValue(madrid) {
            CareLinkReadingParser.history(data, now: utc.date(from: "2026-10-25T02:10:00Z")!)
        }
        XCTAssertEqual(samples.map(\.timestamp), [utc.date(from: "2026-10-25T00:30:00Z"), utc.date(from: "2026-10-25T00:55:00Z"), utc.date(from: "2026-10-25T02:00:00Z")])
    }

    func testRepeatedHourHistoryStaysInOrder() throws {
        let times = ["2026-10-25T01:55:00", "2026-10-25T02:30:00", "2026-10-25T02:55:00",
                     "2026-10-25T02:05:00", "2026-10-25T02:30:00", "2026-10-25T03:00:00"]
        let payload: [String: Any] = ["sgs": times.enumerated().map { ["sg": 100 + $0.offset, "datetime": $0.element + ".000Z"] }]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let samples = CareLinkReadingParser.$pumpTimeZone.withValue(madrid) {
            CareLinkReadingParser.history(data, now: utc.date(from: "2026-10-25T02:10:00Z")!)
        }
        XCTAssertEqual(samples.map(\.glucose), [100, 101, 102, 103, 104, 105])
        XCTAssertEqual(samples[4].timestamp, utc.date(from: "2026-10-25T01:30:00Z"))
        XCTAssertEqual(samples[5].timestamp, utc.date(from: "2026-10-25T02:00:00Z"))
    }

    func testOffsetSuffixIsIgnoredInFavourOfTheWallClock() {
        XCTAssertEqual(
            CareLinkReadingParser.pumpClockDate("2026-07-01T16:30:00.000-00:00", timeZone: madrid),
            utc.date(from: "2026-07-01T14:30:00Z")
        )
    }

    func testTwoHourOldReadingIsNotMistakenForAFreshOne() throws {
        // Sensor lost for two hours while the pump keeps uploading: the old
        // value must come out two hours old, not "0 min".
        let receivedAt = utc.date(from: "2026-07-01T14:31:00Z")!
        let reading = try parse([
            "lastSG": ["sg": 140, "datetime": "2026-07-01T14:30:00Z"],
            "lastMedicalDeviceDataUpdateServerTime": Int(receivedAt.timeIntervalSince1970 * 1000)
        ], receivedAt: receivedAt)

        XCTAssertEqual(
            FreshnessPolicy.standard.classify(sourceTimestamp: reading.sourceTimestamp, now: receivedAt),
            .stale
        )
    }

    /// A pump clock ahead of the phone's (summer time not changed on the pump, a trip): the live
    /// reading is refused, so the history that would be stored hours late is not recorded either.
    func testPumpClockAheadOfThePhoneStoresNoHistory() throws {
        let now = utc.date(from: "2026-07-01T14:31:00Z")!
        let data = try JSONSerialization.data(withJSONObject: [
            "lastSG": ["sg": 140, "datetime": "2026-07-01T16:30:00.000Z"],
            "sgs": [["sg": 120, "datetime": "2026-07-01T14:25:00.000Z"], ["sg": 140, "datetime": "2026-07-01T16:30:00.000Z"]]
        ])
        XCTAssertThrowsError(try CareLinkReadingParser.$pumpTimeZone.withValue(TimeZone(identifier: "UTC")!) {
            try CareLinkAPI.snapshot(from: data, now: now)
        }) { XCTAssertEqual($0 as? GlucoseSourceError, .pumpClockAhead(minutes: 120)) }
    }

    /// The live reading and the history list name the same instant: stored once, at its own time.
    func testLiveReadingAndHistoryAgreeOnTheTime() throws {
        let now = utc.date(from: "2026-07-01T14:31:00Z")!
        let data = try JSONSerialization.data(withJSONObject: [
            "lastSG": ["sg": 140, "timestamp": "2026-07-01T16:30:00.000-00:00"],
            "sgs": [["sg": 120, "timestamp": "2026-07-01T16:25:00.000-00:00"], ["sg": 140, "timestamp": "2026-07-01T16:30:00.000-00:00"]]
        ])
        let snapshot = try CareLinkReadingParser.$pumpTimeZone.withValue(madrid) {
            try CareLinkAPI.snapshot(from: data, now: now)
        }
        XCTAssertEqual(snapshot.reading.sourceTimestamp, utc.date(from: "2026-07-01T14:30:00Z"))
        XCTAssertEqual(snapshot.history.last?.timestamp, snapshot.reading.sourceTimestamp)
    }

    func testHistoryUsesTheSameClock() throws {
        let now = utc.date(from: "2026-07-01T14:31:00Z")!
        let data = try JSONSerialization.data(withJSONObject: [
            "sgs": [["sg": 120, "datetime": "2026-07-01T16:25:00.000Z"]]
        ])
        let history = CareLinkReadingParser.$pumpTimeZone.withValue(madrid) {
            CareLinkReadingParser.history(data, now: now)
        }
        XCTAssertEqual(history.map(\.timestamp), [utc.date(from: "2026-07-01T14:25:00Z")!])
    }
}
