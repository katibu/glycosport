import XCTest
@testable import Glycosport

final class GlucoseRangeTests: XCTestCase {
    func testColourBandsFollowTheTargetRangeAnd250() {
        XCTAssertEqual(GlucoseRange.level(mgdl: 69, low: 70, high: 180), .critical)
        XCTAssertEqual(GlucoseRange.level(mgdl: 70, low: 70, high: 180), .inRange)
        XCTAssertEqual(GlucoseRange.level(mgdl: 180, low: 70, high: 180), .inRange)
        XCTAssertEqual(GlucoseRange.level(mgdl: 181, low: 70, high: 180), .high)
        XCTAssertEqual(GlucoseRange.level(mgdl: 250, low: 70, high: 180), .high)
        XCTAssertEqual(GlucoseRange.level(mgdl: 251, low: 70, high: 180), .critical)
    }
}
