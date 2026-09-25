import HealthKit
import XCTest
@testable import Glycosport

final class HealthExportTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testGlucoseSampleIsMgdlWithStableSyncIdentifier() {
        let sample = HealthSamples.glucose(GlucoseSample(timestamp: now, glucose: 112))

        XCTAssertEqual(sample.quantityType, HKQuantityType(.bloodGlucose))
        XCTAssertEqual(sample.quantity.doubleValue(for: HealthSamples.mgdl), 112)
        XCTAssertEqual(sample.startDate, now)
        XCTAssertEqual(sample.metadata?[HKMetadataKeySyncIdentifier] as? String, "glycosport.glucose.1800000000")
        XCTAssertEqual(sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool, false)
    }

    func testInsulinIsRecordedAsUserEnteredBolus() {
        let id = UUID()
        let sample = HealthSamples.intervention(SessionIntervention(
            id: id, sessionStart: now, timestamp: now, kind: .insulin, amount: 1.5
        ))

        XCTAssertEqual(sample.quantityType, HKQuantityType(.insulinDelivery))
        XCTAssertEqual(sample.quantity.doubleValue(for: .internationalUnit()), 1.5)
        XCTAssertEqual(sample.metadata?[HKMetadataKeyInsulinDeliveryReason] as? Int, HKInsulinDeliveryReason.bolus.rawValue)
        XCTAssertEqual(sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool, true)
        XCTAssertEqual(sample.metadata?[HKMetadataKeySyncIdentifier] as? String, "glycosport.intervention.\(id.uuidString)")
    }

    func testCarbohydratesAreGrams() {
        let sample = HealthSamples.intervention(SessionIntervention(
            sessionStart: now, timestamp: now, kind: .carbohydrates, amount: 30
        ))
        XCTAssertEqual(sample.quantityType, HKQuantityType(.dietaryCarbohydrates))
        XCTAssertEqual(sample.quantity.doubleValue(for: .gram()), 30)
    }

    func testOnlyNewGlucoseIsPendingOncePerTimestamp() {
        let samples = [
            GlucoseSample(timestamp: now.addingTimeInterval(-600), glucose: 100),
            GlucoseSample(timestamp: now.addingTimeInterval(-300), glucose: 105),
            GlucoseSample(timestamp: now, glucose: 110),
            GlucoseSample(timestamp: now, glucose: 110)
        ]
        let pending = HealthSamples.pendingGlucose(samples, after: now.addingTimeInterval(-600))

        XCTAssertEqual(pending.map(\.glucose), [105, 110])
        XCTAssertEqual(HealthSamples.pendingGlucose(samples, after: nil).count, 3)
    }
}
