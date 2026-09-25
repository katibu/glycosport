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
        // E.g. pump local time (UTC+2) read as UTC: two hours "in the future".
        XCTAssertThrowsError(try parse(["lastSG": lastSG(140, secondsAgo: -2 * 60 * 60)])) { error in
            guard case CareLinkAPIError.invalidReading(let diagnostic) = error else {
                return XCTFail("Unexpected error \(error)")
            }
            XCTAssertTrue(diagnostic.contains("respecteIPhone=7200s"))
            XCTAssertFalse(diagnostic.contains("140"))
        }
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
