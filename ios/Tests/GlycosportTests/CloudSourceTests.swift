import XCTest
@testable import Glycosport

/// Answers shaped like the real LibreLinkUp and Dexcom Share ones (fields as the open clients that
/// work today read them); values are made up.
final class CloudSourceTests: XCTestCase {
    private func json(_ object: Any) throws -> Data { try JSONSerialization.data(withJSONObject: object) }

    func testLibreLinkUpLoginFollowsRegionThenReturnsTicket() throws {
        XCTAssertEqual(try LibreLinkUpParser.login(json(["status": 0, "data": ["redirect": true, "region": "DE"]])), .redirect("de"))
        let ticket = try LibreLinkUpParser.login(json([
            "status": 0,
            "data": ["user": ["id": "abc-123"], "authTicket": ["token": "t0k", "expires": 1_900_000_000, "duration": 15_552_000_000]]
        ]))
        XCTAssertEqual(ticket, .ticket("t0k", Date(timeIntervalSince1970: 1_900_000_000), "abc-123"))
        // Account-Id is the SHA-256 of the user id, in lowercase hex.
        XCTAssertEqual(LibreLinkUpParser.accountID("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testLibreLinkUpWrongPasswordAndPendingTermsAreTold() throws {
        XCTAssertThrowsError(try LibreLinkUpParser.login(json(["status": 2, "error": ["message": "notAuthenticated"]]))) {
            XCTAssertEqual($0 as? GlucoseSourceError, .authenticationRequired)
        }
        XCTAssertThrowsError(try LibreLinkUpParser.login(json(["status": 4, "data": ["step": ["type": "tou"]]]))) {
            guard case .invalidReading = $0 as? GlucoseSourceError else { return XCTFail("\($0)") }
        }
    }

    func testLibreLinkUpGraphKeepsSensorTimeTrendAndHistory() throws {
        let now = Date(timeIntervalSince1970: 1_761_473_000)   // 26 Oct 2025 10:03:20 UTC
        let data = try json(["status": 0, "data": [
            "connection": ["glucoseMeasurement": ["ValueInMgPerDl": 142, "TrendArrow": 4, "FactoryTimestamp": "10/26/2025 10:00:00 AM", "Timestamp": "10/26/2025 11:00:00 AM"]],
            "graphData": [
                ["ValueInMgPerDl": 120, "FactoryTimestamp": "10/26/2025 9:50:00 AM"],
                ["ValueInMgPerDl": 131, "FactoryTimestamp": "10/26/2025 9:55:00 AM"]
            ]
        ]])
        let snapshot = try LibreLinkUpParser.snapshot(data, now: now)
        XCTAssertEqual(snapshot.reading.glucose, 142)
        XCTAssertEqual(snapshot.reading.trend, .upRight)
        // FactoryTimestamp is UTC; the local "Timestamp" would make it an hour newer.
        XCTAssertEqual(snapshot.reading.sourceTimestamp, Date(timeIntervalSince1970: 1_761_472_800))
        XCTAssertEqual(snapshot.history.map(\.glucose), [120, 131, 142])
        XCTAssertNil(snapshot.metrics.activeInsulin)
    }

    func testLibreLinkUpWithoutMeasurementIsNoSensorReading() throws {
        let data = try json(["status": 0, "data": ["connection": ["glucoseMeasurement": ["ValueInMgPerDl": 0]], "graphData": []]])
        XCTAssertThrowsError(try LibreLinkUpParser.snapshot(data, now: Date())) {
            XCTAssertEqual($0 as? GlucoseSourceError, .noSensorReading)
        }
    }

    func testDexcomShareTakesNewestReadingAndBothTrendForms() throws {
        let now = Date(timeIntervalSince1970: 1_761_473_000)
        let data = try json([
            ["WT": "Date(1761472800000)", "ST": "Date(1761472800000)", "DT": "Date(1761472800000+0100)", "Value": 118, "Trend": "FortyFiveDown"],
            ["WT": "Date(1761472500000)", "ST": "Date(1761472500000)", "DT": "Date(1761472500000+0100)", "Value": 124, "Trend": 4]
        ])
        let snapshot = try DexcomShareParser.snapshot(data, now: now)
        XCTAssertEqual(snapshot.reading.glucose, 118)
        XCTAssertEqual(snapshot.reading.trend, .downRight)
        XCTAssertEqual(snapshot.reading.sourceTimestamp, Date(timeIntervalSince1970: 1_761_472_800))
        XCTAssertEqual(snapshot.history.map(\.glucose), [124, 118])
        XCTAssertThrowsError(try DexcomShareParser.snapshot(json([[String: Any]]()), now: now)) {
            XCTAssertEqual($0 as? GlucoseSourceError, .noSensorReading)
        }
    }

    /// A reading from the future (a wrong clock or time zone) is refused, never shown as fresh.
    func testCloudReadingFromTheFutureIsRefused() throws {
        let now = Date(timeIntervalSince1970: 1_761_472_800 - 3600)
        let data = try json([["WT": "Date(1761472800000)", "Value": 118, "Trend": "Flat"]])
        XCTAssertThrowsError(try DexcomShareParser.snapshot(data, now: now)) {
            guard case .invalidReading = $0 as? GlucoseSourceError else { return XCTFail("\($0)") }
        }
    }
}
