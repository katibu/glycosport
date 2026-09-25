import XCTest
@testable import Glycosport

@MainActor
final class DataPathTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func reading(minutesAgo: Double) throws -> GlucoseReading {
        let timestamp = now.addingTimeInterval(-minutesAgo * 60)
        return try GlucoseReading(glucose: 120, unit: .mgdl, trend: .flat,
                                  sourceTimestamp: timestamp, receivedTimestamp: timestamp, status: .ok)
    }

    private func evaluate(
        readingMinutesAgo: Double? = 2,
        uploadMinutesAgo: Double? = 2,
        pumpInRange: Bool? = true,
        isOnline: Bool = true,
        careLinkStatus: CareLinkSession.Status = .connected,
        lastSyncFailed: Bool = false,
        garminStatus: GarminBridge.Status = .sent
    ) throws -> DataPathStatus {
        DataPathStatus.evaluate(
            reading: try readingMinutesAgo.map { try reading(minutesAgo: $0) },
            lastUpload: uploadMinutesAgo.map { now.addingTimeInterval(-$0 * 60) },
            pumpInRange: pumpInRange,
            isOnline: isOnline,
            careLinkStatus: careLinkStatus,
            lastSyncFailed: lastSyncFailed,
            garminStatus: garminStatus,
            now: now
        )
    }

    func testHealthyPathHasNoMessage() throws {
        let status = try evaluate()
        XCTAssertTrue(DataPathNode.allCases.allSatisfy { status.states[$0] == .ok })
        XCTAssertNil(status.message)
    }

    func testOfflineBreaksCareLinkAndHidesUpstreamState() throws {
        let status = try evaluate(isOnline: false)
        XCTAssertEqual(status.states[.careLink], .broken)
        XCTAssertEqual(status.states[.miniMedMobile], .unknown)
        XCTAssertEqual(status.states[.pump], .unknown)
        XCTAssertEqual(status.states[.garmin], .ok, "The watch link is Bluetooth and still works")
        XCTAssertNotNil(status.message)
    }

    func testOldUploadPointsAtMiniMedMobile() throws {
        let status = try evaluate(readingMinutesAgo: 40, uploadMinutesAgo: 40)
        XCTAssertEqual(status.states[.careLink], .ok)
        XCTAssertEqual(status.states[.miniMedMobile], .broken)
        XCTAssertEqual(status.states[.pump], .unknown)
    }

    func testFreshUploadWithoutNewGlucosePointsAtTheSensor() throws {
        let status = try evaluate(readingMinutesAgo: 25, uploadMinutesAgo: 1)
        XCTAssertEqual(status.states[.miniMedMobile], .ok)
        XCTAssertEqual(status.states[.pump], .warning)
    }

    func testExpiredSessionAndDisconnectedWatch() throws {
        let status = try evaluate(careLinkStatus: .sessionExpired, garminStatus: .disconnected)
        XCTAssertEqual(status.states[.careLink], .broken)
        XCTAssertEqual(status.states[.garmin], .broken)
    }
}
