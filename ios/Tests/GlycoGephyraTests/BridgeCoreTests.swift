import XCTest
@testable import GlycoGephyra

final class BridgeCoreTests: XCTestCase {
    func testMockSourceProducesValidReading() async throws {
        let reading = try await MockReadingSource().latestReading()
        XCTAssertEqual(reading.glucose, 112)
        XCTAssertEqual(reading.trend, .downRight)
        XCTAssertEqual(reading.status, .ok)
    }

    func testFreshnessPolicyMarksOldReadingAsStale() {
        let now = Date(timeIntervalSince1970: 10_000)
        let source = now.addingTimeInterval(-901)
        XCTAssertEqual(FreshnessPolicy().classify(sourceTimestamp: source, now: now), .stale)
    }

    func testCareLinkParserKeepsOnlyReadingFields() throws {
        let source = Date(timeIntervalSince1970: 1_800_000_000)
        let payload: [String: Any] = [
            "lastSG": ["sg": 121, "datetime": "2027-01-15T08:00:00Z"],
            "lastSGTrend": "DOWN_SLOW",
            "bgUnits": "MGDL",
            "medicalDeviceSerialNumber": "must-not-be-stored"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let reading = try CareLinkReadingParser.parse(data, receivedAt: source)

        XCTAssertEqual(reading.glucose, 121)
        XCTAssertEqual(reading.trend, .downRight)
        XCTAssertEqual(reading.unit, .mgdl)
    }
}
