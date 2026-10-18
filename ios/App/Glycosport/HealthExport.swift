import Foundation
import HealthKit

/// Builds the Apple Health samples Glycosport writes. Every sample carries a
/// sync identifier, so writing the same reading or entry twice never creates
/// a duplicate in Health.
enum HealthSamples {
    static let glucoseType = HKQuantityType(.bloodGlucose)
    static let carbohydratesType = HKQuantityType(.dietaryCarbohydrates)
    static let insulinType = HKQuantityType(.insulinDelivery)
    static let mgdl = HKUnit.gramUnit(with: .milli).unitDivided(by: .literUnit(with: .deci))

    static func glucoseSyncID(_ timestamp: Date) -> String {
        "glycosport.glucose.\(Int(timestamp.timeIntervalSince1970))"
    }

    static func interventionSyncID(_ id: UUID) -> String {
        "glycosport.intervention.\(id.uuidString)"
    }

    /// Sensor glucose from CareLink (always mg/dL).
    static func glucose(_ sample: GlucoseSample) -> HKQuantitySample {
        HKQuantitySample(
            type: glucoseType,
            quantity: HKQuantity(unit: mgdl, doubleValue: Double(sample.glucose)),
            start: sample.timestamp,
            end: sample.timestamp,
            metadata: [
                HKMetadataKeySyncIdentifier: glucoseSyncID(sample.timestamp),
                HKMetadataKeySyncVersion: 1,
                HKMetadataKeyWasUserEntered: false
            ]
        )
    }

    /// Carbohydrates or insulin logged in a session. Insulin entries are doses
    /// the user already took, recorded as bolus; Glycosport never suggests one.
    static func intervention(_ intervention: SessionIntervention) -> HKQuantitySample {
        var metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: interventionSyncID(intervention.id),
            HKMetadataKeySyncVersion: 1,
            HKMetadataKeyWasUserEntered: true
        ]
        switch intervention.kind {
        case .carbohydrates:
            return HKQuantitySample(
                type: carbohydratesType,
                quantity: HKQuantity(unit: .gram(), doubleValue: intervention.amount),
                start: intervention.timestamp, end: intervention.timestamp, metadata: metadata
            )
        case .insulin:
            metadata[HKMetadataKeyInsulinDeliveryReason] = HKInsulinDeliveryReason.bolus.rawValue
            return HKQuantitySample(
                type: insulinType,
                quantity: HKQuantity(unit: .internationalUnit(), doubleValue: intervention.amount),
                start: intervention.timestamp, end: intervention.timestamp, metadata: metadata
            )
        }
    }

    /// Glucose not yet written: newer than the last exported timestamp,
    /// one sample per timestamp, oldest first.
    static func pendingGlucose(_ samples: [GlucoseSample], after watermark: Date?) -> [GlucoseSample] {
        var byTimestamp: [Date: GlucoseSample] = [:]
        for sample in samples where sample.glucose > 0 && watermark.map({ sample.timestamp > $0 }) ?? true {
            byTimestamp[sample.timestamp] = sample
        }
        return byTimestamp.values.sorted { $0.timestamp < $1.timestamp }
    }
}

/// Optional, write-only export to Apple Health. Off until the user enables it.
@MainActor
final class HealthExport: ObservableObject {
    @Published private(set) var isEnabled: Bool
    @Published private(set) var lastError: String?
    @Published private(set) var lastExportAt: Date?

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private let store = HKHealthStore()
    private let defaults = UserDefaults.standard
    private let enabledKey = "health.export.enabled"
    private let glucoseWatermarkKey = "health.export.glucoseWatermark"
    private let exportedInterventionsKey = "health.export.interventionIDs"

    init() {
        isEnabled = HealthExport.isAvailable && UserDefaults.standard.bool(forKey: enabledKey)
    }

    func setEnabled(_ enabled: Bool) async {
        guard enabled else {
            isEnabled = false
            defaults.set(false, forKey: enabledKey)
            return
        }
        guard Self.isAvailable else {
            lastError = L10n.t("Apple Salut no està disponible en aquest dispositiu.", "Apple Salud no está disponible en este dispositivo.", "Apple Health is not available on this device.")
            return
        }
        do {
            try await store.requestAuthorization(
                toShare: [HealthSamples.glucoseType, HealthSamples.carbohydratesType, HealthSamples.insulinType],
                read: []
            )
            isEnabled = true
            lastError = nil
            defaults.set(true, forKey: enabledKey)
        } catch {
            lastError = L10n.t("No s’ha pogut demanar permís a Apple Salut.", "No se ha podido pedir permiso a Apple Salud.", "Could not request Apple Health permission.")
        }
    }

    /// Writes new CareLink glucose. The watermark only advances after a
    /// successful save, so readings missed while the iPhone was locked (Health
    /// data is inaccessible then) are written on the next update.
    func export(glucose samples: [GlucoseSample]) async {
        guard isEnabled, store.authorizationStatus(for: HealthSamples.glucoseType) == .sharingAuthorized else { return }
        let watermark = defaults.object(forKey: glucoseWatermarkKey) as? Date
        let pending = HealthSamples.pendingGlucose(samples, after: watermark)
        guard let newest = pending.last?.timestamp else { return }
        do {
            try await store.save(pending.map(HealthSamples.glucose))
            defaults.set(newest, forKey: glucoseWatermarkKey)
            lastExportAt = Date()
            lastError = nil
        } catch {
            lastError = L10n.t("Apple Salut no ha acceptat la glucosa; es tornarà a provar.", "Apple Salud no ha aceptado la glucosa; se volverá a intentar.", "Apple Health did not accept the glucose; it will retry.")
        }
    }

    /// Writes session entries Health does not have yet. It never deletes: an entry
    /// that leaves the app (old-session cleanup, an unreadable file) stays in Health.
    /// Only an entry the user deletes by hand is removed, through `remove(_:)`.
    func sync(interventions: [SessionIntervention]) async {
        guard isEnabled else { return }
        var exported = Set(defaults.stringArray(forKey: exportedInterventionsKey) ?? [])
        let current = Dictionary(interventions.map { (HealthSamples.interventionSyncID($0.id), $0) }, uniquingKeysWith: { first, _ in first })
        let toSave = current.filter { !exported.contains($0.key) }.map(\.value).filter { isAuthorized(for: $0.kind) }
        do {
            if !toSave.isEmpty {
                try await store.save(toSave.map(HealthSamples.intervention))
                exported.formUnion(toSave.map { HealthSamples.interventionSyncID($0.id) })
            }
            defaults.set(Array(exported), forKey: exportedInterventionsKey)
            lastError = nil
        } catch {
            lastError = L10n.t("Apple Salut no ha acceptat el CH o la insulina; es tornarà a provar.", "Apple Salud no ha aceptado los CH o la insulina; se volverá a intentar.", "Apple Health did not accept the carbohydrates or insulin; it will retry.")
        }
    }

    /// Removes from Health one entry the user deleted in the app.
    func remove(_ intervention: SessionIntervention) async {
        guard isEnabled else { return }
        let id = HealthSamples.interventionSyncID(intervention.id)
        var exported = Set(defaults.stringArray(forKey: exportedInterventionsKey) ?? [])
        guard exported.contains(id) else { return }
        do {
            let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id])
            for type in [HealthSamples.carbohydratesType, HealthSamples.insulinType] {
                _ = try await store.deleteObjects(of: type, predicate: predicate)
            }
            exported.remove(id)
            defaults.set(Array(exported), forKey: exportedInterventionsKey)
            lastError = nil
        } catch {
            lastError = L10n.t("Apple Salut no ha deixat esborrar l'anotació.", "Apple Salud no ha dejado borrar la anotación.", "Apple Health did not let the entry be deleted.")
        }
    }

    private func isAuthorized(for kind: SessionIntervention.Kind) -> Bool {
        let type = kind == .carbohydrates ? HealthSamples.carbohydratesType : HealthSamples.insulinType
        return store.authorizationStatus(for: type) == .sharingAuthorized
    }
}

private extension HKHealthStore {
    func deleteObjects(of type: HKObjectType, predicate: NSPredicate) async throws -> Int {
        try await withCheckedThrowingContinuation { continuation in
            deleteObjects(of: type, predicate: predicate) { _, count, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: count) }
            }
        }
    }
}
