import XCTest
@testable import Glycosport

final class FitImportTests: XCTestCase {
    private let fitStart: UInt32 = 1_200_000_000   // FIT seconds (2027)

    private func le16(_ value: UInt16) -> [UInt8] { [UInt8(value & 0xFF), UInt8(value >> 8)] }
    private func le32(_ value: UInt32) -> [UInt8] { (0..<4).map { UInt8((value >> ($0 * 8)) & 0xFF) } }

    /// A synthetic activity FIT: one session message and hrv messages of 5 R-R values.
    private func fitFile(rr: [UInt16], elapsed: UInt32 = 2_700) -> Data {
        var body: [UInt8] = [0x40, 0, 0] + le16(18) + [3, 253, 4, 0x86, 2, 4, 0x86, 7, 4, 0x86]
        body += [0x00] + le32(fitStart + elapsed) + le32(fitStart) + le32(elapsed * 1000)
        body += [0x41, 0, 0] + le16(78) + [1, 0, 10, 0x84]
        for chunk in stride(from: 0, to: rr.count, by: 5) {
            let values = Array(rr[chunk..<min(chunk + 5, rr.count)]) + Array(repeating: 0xFFFF, count: max(0, chunk + 5 - rr.count))
            body += [0x01] + values.flatMap(le16)
        }
        let header: [UInt8] = [14, 0x20] + le16(2100) + le32(UInt32(body.count)) + Array(".FIT".utf8) + [0, 0]
        return Data(header + body + [0, 0])
    }

    /// 45 minutes alternating 800/810 ms: RMSSD is exactly 10 ms.
    private var steadyRR: [UInt16] {
        var result: [UInt16] = []
        var total = 0
        while total < 45 * 60 * 1000 {
            let value: UInt16 = result.count.isMultiple(of: 2) ? 800 : 810
            result.append(value)
            total += Int(value)
        }
        return result
    }

    func testParsesSessionStartAndBeatToBeatIntervals() throws {
        let activity = try FitFile.parse(fitFile(rr: [800, 810, 790]))
        XCTAssertEqual(activity.start, Date(timeIntervalSince1970: TimeInterval(fitStart) + FitFile.epochOffset))
        XCTAssertEqual(activity.elapsedSeconds, 2_700)
        XCTAssertEqual(activity.rrIntervalsMs, [800, 810, 790], "Invalid 0xFFFF padding is dropped")
    }

    func testRejectsFilesThatAreNotFit() {
        XCTAssertThrowsError(try FitFile.parse(Data("not a fit file at all".utf8)))
    }

    func testRMSSD() {
        XCTAssertEqual(HRVCalculator.rmssd([800, 810, 790, 800])!, (200.0).squareRoot(), accuracy: 0.001)
        XCTAssertNil(HRVCalculator.rmssd([800]))
    }

    func testSessionValuesUseFiveMinuteWindows() throws {
        let values = HRVCalculator.sessionValues(rr: try FitFile.parse(fitFile(rr: steadyRR)).rrIntervalsMs)
        XCTAssertEqual(values.initial!, 10, accuracy: 0.001)
        XCTAssertEqual(values.final!, 10, accuracy: 0.001)
        XCTAssertEqual(values.average!, 10, accuracy: 0.001)
    }

    func testArtefactsAreFilteredOut() {
        XCTAssertEqual(HRVCalculator.clean([800, 2500, 810, 200, 1200, 805]), [800, 810, 805])
    }

    func testTooFewBeatsGiveNoValues() {
        let values = HRVCalculator.sessionValues(rr: [800, 810, 800])
        XCTAssertNil(values.initial)
        XCTAssertNil(values.average)
        XCTAssertEqual(values.beats, 3)
    }

    func testReadsFitInsideStoredZip() throws {
        let fit = [UInt8](fitFile(rr: [800, 810, 790]))
        let name = Array("activity_123.fit".utf8)
        let zip: [UInt8] = [0x50, 0x4B, 0x03, 0x04] + le16(20) + le16(0) + le16(0) + le16(0) + le16(0)
            + le32(0) + le32(UInt32(fit.count)) + le32(UInt32(fit.count)) + le16(UInt16(name.count)) + le16(0)
            + name + fit
        let activity = try FitFile.activity(from: Data(zip))
        XCTAssertEqual(activity.rrIntervalsMs, [800, 810, 790])
    }
}
