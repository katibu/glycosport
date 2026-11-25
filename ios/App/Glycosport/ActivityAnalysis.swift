import Foundation

struct GarminActivitySample: Codable, Equatable, Identifiable {
    let timestamp: Date
    let startTimestamp: Date?
    let timerState: Int
    let elapsedMilliseconds: Int
    let sport: Int?
    let subSport: Int?
    let heartRate: Int?
    let averageHeartRate: Int?
    let heartRateZone: Int?
    let power: Int?
    let averagePower: Int?
    let speed: Double?
    let cadence: Int?
    let distance: Double?
    let calories: Int?
    let altitude: Double?
    let totalAscent: Double?
    let temperature: Double?
    let latitude: Double?
    let longitude: Double?
    let glucose: Int?
    let glucoseTimestamp: Date?
    let temporaryTargetMinutes: Int?
    var hrvRMSSD: Double? = nil

    var id: String { "\(Int((startTimestamp ?? timestamp).timeIntervalSince1970))-\(Int(timestamp.timeIntervalSince1970))" }
}

struct StoredGlucoseSample: Codable, Equatable, Identifiable {
    let timestamp: Date
    let glucose: Int
    var id: Date { timestamp }
}

struct SessionIntervention: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case carbohydrates
        case insulin

        var title: String {
            switch self {
            case .carbohydrates: L10n.t("Hidrats de carboni (CH)", "Hidratos de carbono (CH)", "Carbohydrates (CH)")
            case .insulin: L10n.t("Insulina", "Insulina", "Insulin")
            }
        }

        var shortTitle: String { self == .carbohydrates ? "CH" : L10n.t("Insulina", "Insulina", "Insulin") }
        var unit: String { self == .carbohydrates ? "g" : "U" }
        var id: String { rawValue }
    }

    enum Source: String, Codable {
        case manual
        case garmin
    }

    let id: UUID
    let sessionStart: Date
    let timestamp: Date
    let kind: Kind
    let amount: Double
    let source: Source

    init(
        id: UUID = UUID(),
        sessionStart: Date,
        timestamp: Date,
        kind: Kind,
        amount: Double,
        source: Source = .manual
    ) {
        self.id = id
        self.sessionStart = sessionStart
        self.timestamp = timestamp
        self.kind = kind
        self.amount = amount
        self.source = source
    }
}

struct InterventionGlucoseResponse: Equatable {
    let baseline: Int
    let after15Minutes: Int?
    let after30Minutes: Int?
    let after60Minutes: Int?

    func change(after minutes: Int) -> Int? {
        let value: Int?
        switch minutes {
        case 15: value = after15Minutes
        case 30: value = after30Minutes
        case 60: value = after60Minutes
        default: value = nil
        }
        return value.map { $0 - baseline }
    }
}

enum InterventionAnalyzer {
    static func glucoseResponse(
        to intervention: SessionIntervention,
        glucose: [StoredGlucoseSample]
    ) -> InterventionGlucoseResponse? {
        let ordered = glucose.sorted { $0.timestamp < $1.timestamp }
        guard let baseline = ordered.last(where: {
            $0.timestamp <= intervention.timestamp &&
            intervention.timestamp.timeIntervalSince($0.timestamp) <= 15 * 60
        }) else { return nil }
        return InterventionGlucoseResponse(
            baseline: baseline.glucose,
            after15Minutes: nearestGlucose(in: ordered, to: intervention.timestamp.addingTimeInterval(15 * 60)),
            after30Minutes: nearestGlucose(in: ordered, to: intervention.timestamp.addingTimeInterval(30 * 60)),
            after60Minutes: nearestGlucose(in: ordered, to: intervention.timestamp.addingTimeInterval(60 * 60))
        )
    }

    private static func nearestGlucose(in samples: [StoredGlucoseSample], to target: Date) -> Int? {
        samples.min { abs($0.timestamp.timeIntervalSince(target)) < abs($1.timestamp.timeIntervalSince(target)) }
            .flatMap { abs($0.timestamp.timeIntervalSince(target)) <= 8 * 60 ? $0.glucose : nil }
    }
}

struct ActivityExport: Codable, Equatable {
    let version: Int
    let activitySamples: [GarminActivitySample]
    let glucoseSamples: [StoredGlucoseSample]
    let sessions: [ExportedActivitySession]
    let interventions: [SessionIntervention]

    init(
        version: Int,
        activitySamples: [GarminActivitySample],
        glucoseSamples: [StoredGlucoseSample],
        sessions: [ExportedActivitySession],
        interventions: [SessionIntervention] = []
    ) {
        self.version = version
        self.activitySamples = activitySamples
        self.glucoseSamples = glucoseSamples
        self.sessions = sessions
        self.interventions = interventions
    }

    /// Every list is optional so exports from earlier versions of the app
    /// (without interventions, HRV, …) still import.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 0
        activitySamples = try c.decodeIfPresent([GarminActivitySample].self, forKey: .activitySamples) ?? []
        glucoseSamples = try c.decodeIfPresent([StoredGlucoseSample].self, forKey: .glucoseSamples) ?? []
        sessions = try c.decodeIfPresent([ExportedActivitySession].self, forKey: .sessions) ?? []
        interventions = try c.decodeIfPresent([SessionIntervention].self, forKey: .interventions) ?? []
    }
}

struct SessionImportResult: Equatable {
    let sessionsInFile: Int
    let newSessions: Int
    let newInterventions: Int
}

struct ExportedActivitySession: Codable, Equatable {
    let name: String
    let startedAt: Date
    let endedAt: Date
    let durationMinutes: Int
    var previousNightHRV: Double? = nil
    var initialHRV: Double? = nil
    var finalHRV: Double? = nil
    var averageHRV: Double? = nil
}

struct SessionHRVArchive: Codable, Equatable {
    let sessionStart: Date
    var previousNight: Double?
    var initial: Double?
    var final: Double?
    var average: Double?
    var updatedAt: Date
}

struct ActivitySessionMetadata: Codable, Equatable {
    let sessionStart: Date
    var customName: String
}

struct SessionGlucoseArchive: Codable, Equatable {
    let sessionStart: Date
    var samples: [StoredGlucoseSample]
}

struct ActivitySummary: Equatable, Identifiable {
    enum Classification: String {
        case aerobic, anaerobic, resistance, prolonged, insufficientData

        var title: String {
            switch self {
            case .aerobic: L10n.t("Aeròbica", "Aeróbica", "Aerobic")
            case .anaerobic: L10n.t("Anaeròbica", "Anaeróbica", "Anaerobic")
            case .resistance: L10n.t("Resistència", "Resistencia", "Resistance")
            case .prolonged: L10n.t("Activitat prolongada", "Actividad prolongada", "Prolonged activity")
            case .insufficientData: L10n.t("Dades insuficients", "Datos insuficientes", "Insufficient data")
            }
        }
    }

    let startedAt: Date
    let durationMinutes: Int
    let classification: Classification
    let classificationReason: String
    let averageHeartRate: Int?
    let averageGlucose: Int?
    let initialGlucose: Int?
    let latestGlucose: Int?
    let glucoseChange: Int?
    let sampleCount: Int
    let sport: Int?
    let subSport: Int?
    let averageTemperature: Double?
    let startLatitude: Double?
    let startLongitude: Double?
    let endLatitude: Double?
    let endLongitude: Double?
    var customName: String? = nil
    var previousNightHRV: Double? = nil
    var initialHRV: Double? = nil
    var finalHRV: Double? = nil
    var averageHRV: Double? = nil
    var id: Date { startedAt }

    var activityName: String {
        if let customName, !customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return customName
        }
        return garminActivityName
    }

    var garminActivityName: String {
        if subSport == 19 { return L10n.t("Flexibilitat / ioga", "Flexibilidad / yoga", "Flexibility / yoga") }
        if subSport == 20 { return L10n.t("Força", "Fuerza", "Strength") }
        switch sport {
        case 1: return L10n.t("Cursa", "Carrera", "Running")
        case 2: return L10n.t("Ciclisme", "Ciclismo", "Cycling")
        case 5: return L10n.t("Natació", "Natación", "Swimming")
        case 10: return L10n.t("Entrenament", "Entrenamiento", "Training")
        case 11: return L10n.t("Marxa", "Caminata", "Walking")
        case 17: return L10n.t("Senderisme", "Senderismo", "Hiking")
        default: return L10n.t("Activitat Garmin", "Actividad Garmin", "Garmin activity")
        }
    }
}

enum ActivityAnalyzer {
    static func summary(
        for samples: [GarminActivitySample],
        glucoseSamples storedGlucose: [StoredGlucoseSample] = []
    ) -> ActivitySummary? {
        guard let first = samples.min(by: { $0.timestamp < $1.timestamp }) else { return nil }
        let ordered = samples.sorted { $0.timestamp < $1.timestamp }
        let elapsed = ordered.map(\.elapsedMilliseconds).max() ?? 0
        let duration = max(0, elapsed / 60_000)
        let zones = ordered.compactMap(\.heartRateZone)
        let highIntensityShare = zones.isEmpty ? 0 : Double(zones.filter { $0 >= 4 }.count) / Double(zones.count)
        let activeZoneShare = zones.isEmpty ? 0 : Double(zones.filter { $0 >= 2 && $0 <= 3 }.count) / Double(zones.count)
        let subSport = ordered.compactMap(\.subSport).last
        let sport = ordered.compactMap(\.sport).last

        let classification: ActivitySummary.Classification
        let reason: String
        if duration >= 90 {
            classification = .prolonged
            reason = L10n.t("Durada igual o superior a 90 minuts.", "Duración igual o superior a 90 minutos.", "Duration of 90 minutes or longer.")
        } else if subSport == 19 || subSport == 20 || sport == 10 {
            classification = .resistance
            reason = L10n.t("Perfil Garmin de força o flexibilitat.", "Perfil Garmin de fuerza o flexibilidad.", "Garmin strength or flexibility profile.")
        } else if zones.count >= 3 && highIntensityShare >= 0.30 {
            classification = .anaerobic
            reason = L10n.t("Almenys el 30% de les mostres són a les zones 4–5.", "Al menos el 30% de las muestras están en las zonas 4–5.", "At least 30% of samples are in zones 4–5.")
        } else if zones.count >= 3 && activeZoneShare >= 0.50 {
            classification = .aerobic
            reason = L10n.t("Almenys el 50% de les mostres són a les zones 2–3.", "Al menos el 50% de las muestras están en las zonas 2–3.", "At least 50% of samples are in zones 2–3.")
        } else if duration >= 10, sport.map([1, 2, 5, 11, 17].contains) == true {
            classification = .aerobic
            reason = L10n.t(
                "Classificació estimada segons el perfil d’activitat Garmin; no s’han rebut prou dades de zones cardíaques.",
                "Clasificación estimada según el perfil de actividad Garmin; no se han recibido suficientes datos de zonas cardíacas.",
                "Estimated from the Garmin activity profile; not enough heart-rate zone data was received."
            )
        } else {
            classification = .insufficientData
            reason = L10n.t("Encara no hi ha prou durada o dades de freqüència cardíaca.", "Todavía no hay suficiente duración o datos de frecuencia cardíaca.", "There is not enough duration or heart-rate data yet.")
        }

        let heartRates = ordered.compactMap(\.heartRate)
        let hrv = ordered.compactMap(\.hrvRMSSD)
        let sessionStart = ordered.compactMap(\.startTimestamp).min()
            ?? first.timestamp.addingTimeInterval(-TimeInterval(first.elapsedMilliseconds) / 1_000)
        let sessionEnd = ordered.last?.timestamp ?? first.timestamp
        let reconciledGlucose = storedGlucose
            .filter { $0.timestamp >= sessionStart && $0.timestamp <= sessionEnd }
            .sorted { $0.timestamp < $1.timestamp }
            .map(\.glucose)
        let glucose = reconciledGlucose.isEmpty ? ordered.compactMap(\.glucose) : reconciledGlucose
        let initialGlucose = glucose.first
        let latestGlucose = glucose.last
        var summary = ActivitySummary(
            startedAt: sessionStart,
            durationMinutes: duration,
            classification: classification,
            classificationReason: reason,
            averageHeartRate: average(heartRates),
            averageGlucose: average(glucose),
            initialGlucose: initialGlucose,
            latestGlucose: latestGlucose,
            glucoseChange: initialGlucose.flatMap { initial in latestGlucose.map { $0 - initial } },
            sampleCount: ordered.count,
            sport: sport, subSport: subSport,
            averageTemperature: averageDouble(ordered.compactMap(\.temperature)),
            startLatitude: ordered.compactMap(\.latitude).first,
            startLongitude: ordered.compactMap(\.longitude).first,
            endLatitude: ordered.compactMap(\.latitude).last,
            endLongitude: ordered.compactMap(\.longitude).last
        )
        summary.initialHRV = hrv.first
        summary.finalHRV = hrv.last
        summary.averageHRV = averageDouble(hrv)
        return summary
    }

    private static func average(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        return Int((Double(values.reduce(0, +)) / Double(values.count)).rounded())
    }

    private static func averageDouble(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}

enum ActivitySessionGrouper {
    /// Garmin can emit an initial timer-state sample before `Activity.Info.startTime`
    /// is available. Associate only those inferred starts that are very close to
    /// an explicit Garmin start, avoiding a second empty session.
    static let preStartSeconds: TimeInterval = 15 * 60

    static func groups(_ samples: [GarminActivitySample]) -> [[GarminActivitySample]] {
        let explicitStarts = Array(Set(samples.compactMap(\.startTimestamp))).sorted()
        let grouped = Dictionary(grouping: samples) { sample -> Int in
            let inferred = sample.timestamp.addingTimeInterval(-TimeInterval(sample.elapsedMilliseconds) / 1_000)
            let candidate = sample.startTimestamp ?? matchingExplicitStart(for: sample, inferred: inferred, in: explicitStarts) ?? inferred
            return Int(candidate.timeIntervalSince1970)
        }
        return grouped.values.map { $0.sorted { $0.timestamp < $1.timestamp } }
    }

    static func exportableSamples(in group: [GarminActivitySample]) -> [GarminActivitySample] {
        let hasExplicitActivity = group.contains { $0.startTimestamp != nil && $0.elapsedMilliseconds > 0 }
        guard hasExplicitActivity else { return group }
        return group.filter { sample in
            !(sample.startTimestamp == nil && sample.elapsedMilliseconds == 0 && sample.timerState != 3)
        }
    }

    private static func matchingExplicitStart(
        for sample: GarminActivitySample,
        inferred: Date,
        in starts: [Date]
    ) -> Date? {
        let close = starts
            .map { ($0, abs($0.timeIntervalSince(inferred))) }
            .filter { $0.1 <= 120 }
            .min { $0.1 < $1.1 }?.0
        if let close {
            return close
        }

        let elapsed = TimeInterval(sample.elapsedMilliseconds) / 1_000
        // Waiting on the start screen (GPS, a gel) sends samples before the timer has a
        // start: they belong to the start that follows within 15 minutes.
        if elapsed == 0, let next = starts.first(where: {
            let ahead = $0.timeIntervalSince(sample.timestamp)
            return ahead >= 0 && ahead <= preStartSeconds
        }) {
            return next
        }

        // A stop-state sample may lose startTime. elapsedTime excludes pauses,
        // so timestamp-elapsed can be far from the real start. Attach it to the
        // most recent explicit start only when its elapsed duration fits inside
        // that activity's wall-clock window.
        if elapsed == 0, sample.timerState != 3 {
            return starts.reversed().first { start in
                let wallClock = sample.timestamp.timeIntervalSince(start)
                return wallClock >= 0 && wallClock <= 12 * 60 * 60
            }
        }
        return starts.reversed().first { start in
            let wallClock = sample.timestamp.timeIntervalSince(start)
            guard wallClock >= 0, elapsed > 0 else { return false }
            return wallClock + 120 >= elapsed && wallClock - elapsed <= 12 * 60 * 60
        }
    }
}

/// Builds before 23 October 2026 stored some CareLink readings late by the pump's UTC offset
/// (two hours in Spanish summer): the 30-day Dashboard history always, the `sgs` list until
/// 25 September. A stored reading keeps no origin, so a late series is recognised by what the
/// watch received live during the session, and only then moved back. Nothing is removed.
enum GlucoseTimeRepair {
    /// `samples` are one session's archived readings; `watch` the readings sent to the watch
    /// during it (`GarminActivitySample.glucose` at `glucoseTimestamp`).
    /// shortcut: the offset is today's time zone, not the one the pump had then; pass the old
    /// zone's offset to repair readings stored in another one.
    static func repaired(
        _ samples: [StoredGlucoseSample],
        watch: [StoredGlucoseSample],
        offset: (Date) -> TimeInterval = { TimeInterval(TimeZone.current.secondsFromGMT(for: $0)) }
    ) -> [StoredGlucoseSample] {
        func seconds(_ sample: StoredGlucoseSample) -> Int { Int(sample.timestamp.timeIntervalSince1970) }
        // One origin keeps the same seconds within the minute (give or take one) for days.
        let series = Dictionary(grouping: samples) { (seconds($0) % 60 + 1) % 60 / 3 }.values
        // A series holding a reading the watch received at that same second is the live one.
        let seen = Set(watch.map { [seconds($0), $0.glucose] })
        func isLive(_ group: [StoredGlucoseSample]) -> Bool {
            group.contains { sample in (-1...1).contains { seen.contains([seconds(sample) + $0, sample.glucose]) } }
        }
        let reference = (watch + series.filter(isLive).joined()).sorted { $0.timestamp < $1.timestamp }
        guard !reference.isEmpty else { return samples }
        /// Median difference with the reference reading at most 4 minutes away, and how many had one.
        func disagreement(_ group: [StoredGlucoseSample], movedBy shift: (Date) -> TimeInterval) -> (median: Int, count: Int) {
            let differences = group.compactMap { sample -> Int? in
                let time = sample.timestamp.addingTimeInterval(-shift(sample.timestamp))
                func distance(_ other: StoredGlucoseSample) -> TimeInterval { abs(other.timestamp.timeIntervalSince(time)) }
                guard let nearest = reference.min(by: { distance($0) < distance($1) }),
                      distance(nearest) <= 4 * 60 else { return nil }
                return abs(nearest.glucose - sample.glucose)
            }.sorted()
            return (differences.isEmpty ? 0 : differences[differences.count / 2], differences.count)
        }
        var moved: [StoredGlucoseSample] = []
        var kept: [StoredGlucoseSample] = []
        for group in series {
            let here = disagreement(group, movedBy: { _ in 0 })
            let there = disagreement(group, movedBy: offset)
            // Moved only when the watch contradicts it where it is (three readings or more, 20 mg/dL)
            // and, if it can be checked where it would land, agrees with it there.
            let late = !isLive(group) && here.count >= 3 && here.median >= 20
                && (there.count < 3 || (there.median < 20 && there.median + 15 <= here.median))
            if late {
                moved += group.map { StoredGlucoseSample(timestamp: $0.timestamp.addingTimeInterval(-offset($0.timestamp)), glucose: $0.glucose) }
            } else {
                kept += group
            }
        }
        // At the same second, the reading that was already there wins.
        return ActivityLog.deduplicatedGlucose(moved + kept)
    }
}

@MainActor
final class ActivityLog: ObservableObject {
    @Published private(set) var samples: [GarminActivitySample] = []
    @Published private(set) var glucoseSamples: [StoredGlucoseSample] = []
    @Published private(set) var summaries: [ActivitySummary] = []
    private var groupedSamples: [[GarminActivitySample]] = []
    private var groupsByStart: [Int64: [GarminActivitySample]] = [:]
    private var cachedFiveMinuteGlucose: [StoredGlucoseSample] = []
    private var sessionFiveMinuteGlucose: [Int64: [StoredGlucoseSample]] = [:]
    func recentSummaries(now: Date = Date()) -> [ActivitySummary] {
        summaries.filter { $0.startedAt >= now.addingTimeInterval(-48 * 60 * 60) }
    }

    func needsGlucoseReconciliation(now: Date = Date(), withinHours hours: Int = 30 * 24) -> Bool {
        let oldest = now.addingTimeInterval(-TimeInterval(hours * 60 * 60))
        return summaries.contains { summary in
            summary.startedAt >= oldest && glucoseDuring(summary).isEmpty
        }
    }

    private static let filename = "glycosport-activity-samples-v1.json"
    private static let glucoseFilename = "glycosport-glucose-samples-v1.json"
    private static let metadataFilename = "glycosport-session-metadata-v1.json"
    private static let sessionGlucoseFilename = "glycosport-session-glucose-v1.json"
    private static let sessionHRVFilename = "glycosport-session-hrv-v1.json"
    private static let interventionsFilename = "glycosport-session-interventions-v1.json"
    private var sessionMetadata: [ActivitySessionMetadata] = []
    private var sessionGlucoseArchives: [SessionGlucoseArchive] = []
    private var sessionHRVArchives: [SessionHRVArchive] = []
    @Published private(set) var interventions: [SessionIntervention] = []

    init() {
        if let stored = Self.loadStored([GarminActivitySample].self, from: Self.storageURL) {
            samples = stored
        }
        if let stored = Self.loadStored([StoredGlucoseSample].self, from: Self.glucoseStorageURL) {
            glucoseSamples = Self.deduplicatedGlucose(stored)
            if glucoseSamples.count != stored.count { persistGlucose() }
        }
        if let stored = Self.loadStored([ActivitySessionMetadata].self, from: Self.metadataStorageURL) {
            sessionMetadata = stored
        }
        if let stored = Self.loadStored([SessionGlucoseArchive].self, from: Self.sessionGlucoseStorageURL) {
            sessionGlucoseArchives = stored
        }
        if let stored = Self.loadStored([SessionHRVArchive].self, from: Self.sessionHRVStorageURL) {
            sessionHRVArchives = stored
        }
        if let stored = Self.loadStored([SessionIntervention].self, from: Self.interventionsStorageURL) {
            interventions = stored.sorted { $0.timestamp < $1.timestamp }
        }
        rebuildDerivedState()
        repairSessionGlucoseTimes()
    }

    /// Moves late readings in the session archives back to their time (see `GlucoseTimeRepair`).
    /// The file as it was before the first change stays beside it as `….before-time-repair.json`.
    private func repairSessionGlucoseTimes() {
        var changed = false
        for index in sessionGlucoseArchives.indices {
            let archive = sessionGlucoseArchives[index]
            let watch = (groupsByStart[sessionKey(archive.sessionStart)] ?? []).compactMap { sample in
                sample.glucose.flatMap { glucose in
                    sample.glucoseTimestamp.map { StoredGlucoseSample(timestamp: $0, glucose: glucose) }
                }
            }
            let repaired = GlucoseTimeRepair.repaired(archive.samples, watch: watch)
            guard repaired != Self.deduplicatedGlucose(archive.samples) else { continue }
            sessionGlucoseArchives[index].samples = repaired
            changed = true
        }
        guard changed else { return }
        let backup = Self.sessionGlucoseStorageURL.deletingPathExtension().appendingPathExtension("before-time-repair.json")
        try? FileManager.default.copyItem(at: Self.sessionGlucoseStorageURL, to: backup)
        persistSessionGlucose()
        sessionFiveMinuteGlucose.removeAll(keepingCapacity: true)
        rebuildSummaries()
    }

    func recordGlucose(_ history: [GlucoseSample], current: GlucoseReading) {
        recordGlucose(
            history + [GlucoseSample(timestamp: current.sourceTimestamp, glucose: current.glucose)]
        )
    }

    func recordGlucose(_ history: [GlucoseSample]) {
        let incoming = history.map { StoredGlucoseSample(timestamp: $0.timestamp, glucose: $0.glucose) }
        guard !incoming.isEmpty else { return }
        var byTimestamp: [Date: StoredGlucoseSample] = [:]
        for sample in glucoseSamples { byTimestamp[sample.timestamp] = sample }
        for sample in incoming { byTimestamp[sample.timestamp] = sample }
        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        // The shared cache is strictly rolling. Long-term retention belongs to
        // the per-session archive created immediately below.
        glucoseSamples = byTimestamp.values.filter { $0.timestamp >= cutoff }
            .sorted { $0.timestamp < $1.timestamp }
        rebuildDerivedState()
        persistGlucose()
        archiveGlucoseForKnownSessions(from: Array(byTimestamp.values))
    }

    nonisolated static func deduplicatedGlucose(_ samples: [StoredGlucoseSample]) -> [StoredGlucoseSample] {
        var byTimestamp: [Date: StoredGlucoseSample] = [:]
        for sample in samples { byTimestamp[sample.timestamp] = sample }
        return byTimestamp.values.sorted { $0.timestamp < $1.timestamp }
    }

    static func fiveMinuteGlucose(_ samples: [StoredGlucoseSample]) -> [StoredGlucoseSample] {
        let interval: TimeInterval = 5 * 60
        let grouped = Dictionary(grouping: samples) {
            Int($0.timestamp.timeIntervalSince1970 / interval)
        }
        return grouped.keys.sorted().compactMap { bucket in
            guard let bucketSamples = grouped[bucket], !bucketSamples.isEmpty else { return nil }
            let ordered = bucketSamples.sorted { $0.timestamp < $1.timestamp }
            let glucose = bucketSamples.map(\.glucose).sorted()
            return StoredGlucoseSample(
                timestamp: ordered[ordered.count / 2].timestamp,
                glucose: glucose[glucose.count / 2]
            )
        }
    }

    func glucoseAfter(_ summary: ActivitySummary) -> [StoredGlucoseSample] {
        let activitySamples = samples(for: summary)
        guard let end = activitySamples.last?.timestamp else { return [] }
        let limit = end.addingTimeInterval(60 * 60)
        return fiveMinuteGlucose(for: summary).filter {
            $0.timestamp > end && $0.timestamp <= limit
        }
    }

    func glucoseDuring(_ summary: ActivitySummary) -> [StoredGlucoseSample] {
        let activitySamples = samples(for: summary)
        guard let first = activitySamples.first, let end = activitySamples.last?.timestamp else { return [] }
        let start = first.startTimestamp ?? first.timestamp
        return fiveMinuteGlucose(for: summary).filter {
            $0.timestamp >= start && $0.timestamp <= end
        }
    }

    func endDate(for summary: ActivitySummary) -> Date {
        samples(for: summary).map(\.timestamp).max() ?? summary.startedAt
    }

    /// Watch entries carry the start the Data Field saw, which can differ by a
    /// few seconds from the session's: match within 2 minutes, like on arrival.
    func interventions(for summary: ActivitySummary) -> [SessionIntervention] {
        interventions.filter { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 120 }
            .sorted { $0.timestamp < $1.timestamp }
    }

    func addIntervention(
        to summary: ActivitySummary,
        at timestamp: Date,
        kind: SessionIntervention.Kind,
        amount: Double
    ) {
        guard amount > 0 else { return }
        interventions.append(SessionIntervention(
            sessionStart: summary.startedAt,
            timestamp: timestamp,
            kind: kind,
            amount: amount
        ))
        interventions.sort { $0.timestamp < $1.timestamp }
        persistInterventions()
    }

    func addGarminIntervention(payload: [String: Any]) {
        guard let rawTimestamp = integer(payload["ts"]),
              let rawKind = payload["kind"] as? String,
              let kind = SessionIntervention.Kind(rawValue: rawKind),
              let amount = number(payload["amount"]), amount > 0 else { return }
        let timestamp = Date(timeIntervalSince1970: TimeInterval(rawTimestamp))
        let explicitStart = integer(payload["start"]).map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let summary = explicitStart.flatMap { start in
            summaries.first { abs($0.startedAt.timeIntervalSince(start)) < 120 }
        } ?? summaries.first { candidate in
            let end = endDate(for: candidate).addingTimeInterval(60 * 60)
            return timestamp >= candidate.startedAt.addingTimeInterval(-ActivitySessionGrouper.preStartSeconds) && timestamp <= end
        }
        // No session yet and no start sent: keep the entry at its own time rather than lose it.
        let sessionStart = summary?.startedAt ?? explicitStart ?? timestamp
        let isDuplicate = interventions.contains {
            $0.source == .garmin && $0.kind == kind &&
            abs($0.timestamp.timeIntervalSince(timestamp)) < 2
        }
        guard !isDuplicate else { return }
        interventions.append(SessionIntervention(
            sessionStart: sessionStart,
            timestamp: timestamp,
            kind: kind,
            amount: amount,
            source: .garmin
        ))
        interventions.sort { $0.timestamp < $1.timestamp }
        persistInterventions()
    }

    func deleteIntervention(_ intervention: SessionIntervention) {
        interventions.removeAll { $0.id == intervention.id }
        persistInterventions()
    }

    /// Merges a JSON export (this or an earlier version of the app) into the
    /// log. Nothing already stored is overwritten.
    func importExport(_ data: Data) throws -> SessionImportResult {
        let export = try JSONDecoder.export.decode(ActivityExport.self, from: data)
        let before = Set(summaries.map { sessionKey($0.startedAt) })

        var byID = Dictionary(samples.map { ($0.id, $0) }, uniquingKeysWith: { existing, _ in existing })
        for sample in export.activitySamples where byID[sample.id] == nil { byID[sample.id] = sample }
        samples = byID.values.sorted { $0.timestamp < $1.timestamp }
        rebuildDerivedState()
        persist()

        // Session glucose goes to the long-term archive; recent glucose also
        // to the rolling 30-day cache.
        let glucose = Self.deduplicatedGlucose(export.glucoseSamples)
        archiveGlucoseForKnownSessions(from: glucose)
        // An export made by an older build can bring late readings back.
        repairSessionGlucoseTimes()
        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        let recent = glucose.filter { $0.timestamp >= cutoff }
        if !recent.isEmpty {
            glucoseSamples = Self.deduplicatedGlucose(recent + glucoseSamples).filter { $0.timestamp >= cutoff }
            persistGlucose()
        }

        let known = Set(interventions.map(\.id))
        // Each id once, and only real amounts: a repeated id would break the Apple Health sync.
        var seen = known
        let newInterventions = export.interventions.filter {
            $0.amount > 0 && $0.amount.isFinite && seen.insert($0.id).inserted
        }
        if !newInterventions.isEmpty {
            interventions = (interventions + newInterventions).sorted { $0.timestamp < $1.timestamp }
            persistInterventions()
        }

        rebuildDerivedState()
        for session in export.sessions {
            guard let summary = summaries.first(where: {
                abs($0.startedAt.timeIntervalSince(session.startedAt)) < 1
            }) else { continue }
            // A name different from the one the app derives was a custom name.
            if metadataName(for: summary.startedAt) == nil, session.name != summary.activityName {
                sessionMetadata.append(ActivitySessionMetadata(sessionStart: summary.startedAt, customName: session.name))
            }
            let hasHRV = [session.previousNightHRV, session.initialHRV, session.finalHRV, session.averageHRV]
                .contains { $0 != nil }
            if hasHRV, hrvArchive(for: summary.startedAt) == nil {
                sessionHRVArchives.append(SessionHRVArchive(
                    sessionStart: summary.startedAt,
                    previousNight: session.previousNightHRV,
                    initial: session.initialHRV,
                    final: session.finalHRV,
                    average: session.averageHRV,
                    updatedAt: Date()
                ))
            }
        }
        persistMetadata()
        persistSessionHRV()
        rebuildSummaries()
        let after = Set(summaries.map { sessionKey($0.startedAt) })
        return SessionImportResult(
            sessionsInFile: export.sessions.count,
            newSessions: after.subtracting(before).count,
            newInterventions: newInterventions.count
        )
    }

    func rename(_ summary: ActivitySummary, to name: String) {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        sessionMetadata.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        if !normalized.isEmpty {
            sessionMetadata.append(ActivitySessionMetadata(sessionStart: summary.startedAt, customName: normalized))
        }
        persistMetadata()
        rebuildSummaries()
    }

    func append(payload: [String: Any], glucoseReading: GlucoseReading?, careLinkMetrics: CareLinkMetrics?) {
        guard let timestamp = integer(payload["ts"]),
              let state = integer(payload["state"]),
              let elapsed = integer(payload["elapsed"]) else { return }
        let sampleDate = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let freshGlucose = glucoseReading.flatMap {
            abs(sampleDate.timeIntervalSince($0.sourceTimestamp)) <= 10 * 60 ? $0 : nil
        }
        let sample = GarminActivitySample(
            timestamp: sampleDate,
            startTimestamp: integer(payload["start"]).map { Date(timeIntervalSince1970: TimeInterval($0)) },
            timerState: state,
            elapsedMilliseconds: elapsed,
            sport: integer(payload["sport"]), subSport: integer(payload["sub"]),
            heartRate: integer(payload["hr"]), averageHeartRate: integer(payload["ahr"]),
            heartRateZone: integer(payload["zone"]), power: integer(payload["pwr"]),
            averagePower: integer(payload["apwr"]), speed: number(payload["spd"]),
            cadence: integer(payload["cad"]), distance: number(payload["dist"]),
            calories: integer(payload["cal"]), altitude: number(payload["alt"]),
            totalAscent: number(payload["asc"]), temperature: number(payload["temp"]),
            latitude: number(payload["lat"]), longitude: number(payload["lon"]),
            glucose: freshGlucose?.glucose,
            glucoseTimestamp: freshGlucose?.sourceTimestamp,
            temporaryTargetMinutes: careLinkMetrics?.temporaryTargetMinutes,
            hrvRMSSD: number(payload["hrv"])
        )
        if samples.last?.id == sample.id { samples[samples.count - 1] = sample } else { samples.append(sample) }
        rebuildDerivedState()
        persist()
        archiveGlucoseForKnownSessions(from: glucoseSamples)
    }

    func samples(for summary: ActivitySummary) -> [GarminActivitySample] {
        groupsByStart[sessionKey(summary.startedAt)] ?? []
    }

    func delete(_ summary: ActivitySummary) {
        let deletedSamples = samples(for: summary)
        let deletedEnd = deletedSamples.last?.timestamp
        let deletedIDs = Set(deletedSamples.map(\.id))
        samples.removeAll { deletedIDs.contains($0.id) }
        rebuildDerivedState()
        persist()
        sessionMetadata.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        persistMetadata()
        sessionGlucoseArchives.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        persistSessionGlucose()
        sessionHRVArchives.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        persistSessionHRV()
        interventions.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 120 }
        persistInterventions()
        if let deletedEnd {
            let deletedPostEnd = deletedEnd.addingTimeInterval(60 * 60)
            let retainedWindows = summaries.compactMap { retained -> ClosedRange<Date>? in
                let retainedSamples = samples(for: retained)
                guard let start = retainedSamples.first.map({ $0.startTimestamp ?? $0.timestamp }),
                      let end = retainedSamples.last?.timestamp else { return nil }
                return start...end.addingTimeInterval(60 * 60)
            }
            glucoseSamples.removeAll { glucose in
                guard glucose.timestamp >= summary.startedAt, glucose.timestamp <= deletedPostEnd else { return false }
                return !retainedWindows.contains { $0.contains(glucose.timestamp) }
            }
            rebuildDerivedState()
            persistGlucose()
        }
    }

    func csv() -> String {
        let header = "record_type,session_name,session_start,session_end,hrv_previous_night_ms,hrv_initial_rmssd_ms,hrv_final_rmssd_ms,hrv_average_rmssd_ms,timestamp,elapsed_minutes,sport,subsport,classification,heart_rate,heart_rate_zone,power,speed,distance,calories,altitude,total_ascent,temperature,latitude,longitude,glucose,glucose_timestamp,temporary_target_remaining_minutes,event_type,event_amount,event_unit,event_source"
        let rows = summaries.flatMap { summary in
            let sessionGlucose = glucoseDuring(summary)
            let sessionEnd = endDate(for: summary)
            return ActivitySessionGrouper.exportableSamples(in: samples(for: summary)).map { sample in
                let recovered = sessionGlucose.min {
                    abs($0.timestamp.timeIntervalSince(sample.timestamp)) <
                        abs($1.timestamp.timeIntervalSince(sample.timestamp))
                }.flatMap { candidate in
                    abs(candidate.timestamp.timeIntervalSince(sample.timestamp)) <= 5 * 60 ? candidate : nil
                }
                let exportedGlucose = recovered?.glucose ?? sample.glucose
                let exportedGlucoseTimestamp = recovered?.timestamp ?? sample.glucoseTimestamp
                return [
                    "activity_sample", csvCell(summary.activityName), iso(summary.startedAt), iso(sessionEnd),
                    optional(summary.previousNightHRV), optional(summary.initialHRV),
                    optional(summary.finalHRV), optional(summary.averageHRV), iso(sample.timestamp),
                    String(format: "%.2f", Double(sample.elapsedMilliseconds) / 60_000),
                    optional(sample.sport), optional(sample.subSport), summary.classification.rawValue,
                    optional(sample.heartRate), optional(sample.heartRateZone), optional(sample.power), optional(sample.speed),
                    optional(sample.distance), optional(sample.calories), optional(sample.altitude), optional(sample.totalAscent),
                    optional(sample.temperature), optional(sample.latitude),
                    optional(sample.longitude), optional(exportedGlucose), exportedGlucoseTimestamp.map(iso) ?? "",
                    optional(sample.temporaryTargetMinutes), "", "", "", ""
                ].joined(separator: ",")
            }
        }
        let eventRows = summaries.flatMap { summary in
            let sessionEnd = endDate(for: summary)
            return interventions(for: summary).map { event in
                [
                    "intervention", csvCell(summary.activityName), iso(summary.startedAt), iso(sessionEnd),
                    optional(summary.previousNightHRV), optional(summary.initialHRV),
                    optional(summary.finalHRV), optional(summary.averageHRV), iso(event.timestamp),
                    String(format: "%.2f", event.timestamp.timeIntervalSince(summary.startedAt) / 60),
                    "", "", summary.classification.rawValue,
                    "", "", "", "", "", "", "", "", "", "", "", "", "", "",
                    event.kind.rawValue, String(format: "%.1f", event.amount), event.kind.unit, event.source.rawValue
                ].joined(separator: ",")
            }
        }
        return ([header] + rows + eventRows).joined(separator: "\n")
    }

    func jsonData() -> Data { Self.encode(exportSnapshot()) }

    /// Everything the JSON export holds; cheap to build, so the slow encoding
    /// can run off the main thread with `encode`.
    func exportSnapshot() -> ActivityExport {
        let activitySamples = ActivitySessionGrouper.groups(samples)
            .flatMap(ActivitySessionGrouper.exportableSamples(in:))
            .sorted { $0.timestamp < $1.timestamp }
        let exportedSessions = summaries.map {
            ExportedActivitySession(
                name: $0.activityName,
                startedAt: $0.startedAt,
                endedAt: endDate(for: $0),
                durationMinutes: $0.durationMinutes,
                previousNightHRV: $0.previousNightHRV,
                initialHRV: $0.initialHRV,
                finalHRV: $0.finalHRV,
                averageHRV: $0.averageHRV
            )
        }
        let archivedAndCached = Self.deduplicatedGlucose(
            glucoseSamples + sessionGlucoseArchives.flatMap(\.samples)
        )
        return ActivityExport(
            version: 5,
            activitySamples: activitySamples,
            glucoseSamples: archivedAndCached,
            sessions: exportedSessions,
            interventions: interventions
        )
    }

    nonisolated static func encode(_ export: ActivityExport) -> Data {
        (try? JSONEncoder.export.encode(export)) ?? Data("{}".utf8)
    }

    private func integer(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        return (value as? NSNumber)?.intValue
    }

    private func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        return (value as? NSNumber)?.doubleValue
    }

    private func persist() { Self.save(samples, to: Self.storageURL) }

    private func hrvArchive(for start: Date) -> SessionHRVArchive? {
        sessionHRVArchives.first { abs($0.sessionStart.timeIntervalSince(start)) < 1 }
    }

    private func persistSessionHRV() { Self.save(sessionHRVArchives, to: Self.sessionHRVStorageURL) }

    private static var sessionHRVStorageURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent(sessionHRVFilename)
    }

    private static var interventionsStorageURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent(interventionsFilename)
    }

    private func persistInterventions() { Self.save(interventions, to: Self.interventionsStorageURL) }

    /// Reads one store file. A file that exists but cannot be read or decoded is moved aside to
    /// `<name>.unreadable-<time>.json` first: the next write would otherwise replace months of data
    /// (sessions, archived glucose, entries) with an empty list.
    static func loadStored<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            // Present but not readable now (before the first unlock, for example): leave it
            // where it is and never write over it until the app is started again.
            unreadableStores.insert(url.path)
            return nil
        }
        do {
            return try JSONDecoder.export.decode(T.self, from: data)
        } catch {
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(stamp).json")
            try? FileManager.default.moveItem(at: url, to: aside)
            return nil
        }
    }

    /// Store files that exist but could not be read at launch; they are never overwritten.
    static var unreadableStores: Set<String> = []

    /// Writes one store file: compact JSON (not the pretty export format), atomically and
    /// protected, unless the file was present but unreadable when the app started.
    static func save<T: Encodable>(_ value: T, to url: URL) {
        guard !unreadableStores.contains(url.path), let data = try? JSONEncoder.store.encode(value) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private static var storageURL: URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return directory.appendingPathComponent("Glycosport", isDirectory: true).appendingPathComponent(filename)
    }

    private static var glucoseStorageURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent(glucoseFilename)
    }

    private static var metadataStorageURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent(metadataFilename)
    }

    private static var sessionGlucoseStorageURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent(sessionGlucoseFilename)
    }

    private func persistGlucose() { Self.save(glucoseSamples, to: Self.glucoseStorageURL) }

    private func persistSessionGlucose() { Self.save(sessionGlucoseArchives, to: Self.sessionGlucoseStorageURL) }

    private func fiveMinuteGlucose(for summary: ActivitySummary) -> [StoredGlucoseSample] {
        let key = sessionKey(summary.startedAt)
        if let cached = sessionFiveMinuteGlucose[key] { return cached }
        let archived = sessionGlucoseArchives.first {
            abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1
        }?.samples ?? []
        guard !archived.isEmpty else { return cachedFiveMinuteGlucose }
        // Callers only read the session and the hour after it; merging the whole
        // 30-day history for every session made the first CSV export take seconds.
        let from = summary.startedAt.addingTimeInterval(-15 * 60)
        let to = endDate(for: summary).addingTimeInterval(75 * 60)
        let nearby = glucoseSamples.filter { $0.timestamp >= from && $0.timestamp <= to }
        let result = Self.fiveMinuteGlucose(Self.deduplicatedGlucose(archived + nearby))
        sessionFiveMinuteGlucose[key] = result
        return result
    }

    private func sessionKey(_ date: Date) -> Int64 {
        Int64(date.timeIntervalSince1970.rounded())
    }

    private func rebuildDerivedState() {
        groupedSamples = ActivitySessionGrouper.groups(samples)
        cachedFiveMinuteGlucose = Self.fiveMinuteGlucose(glucoseSamples)
        sessionFiveMinuteGlucose.removeAll(keepingCapacity: true)
        groupsByStart = Dictionary(groupedSamples.compactMap { group in
            guard let summary = ActivityAnalyzer.summary(for: group) else { return nil }
            return (sessionKey(summary.startedAt), group)
        }, uniquingKeysWith: { existing, _ in existing })
        rebuildSummaries()
    }

    private func rebuildSummaries() {
        let names = Dictionary(sessionMetadata.map {
            (sessionKey($0.sessionStart), $0.customName)
        }, uniquingKeysWith: { _, newest in newest })
        let hrv = Dictionary(sessionHRVArchives.map {
            (sessionKey($0.sessionStart), $0)
        }, uniquingKeysWith: { _, newest in newest })
        summaries = groupedSamples.compactMap { group -> ActivitySummary? in
            guard var summary = ActivityAnalyzer.summary(
                for: group,
                glucoseSamples: cachedFiveMinuteGlucose
            ) else { return nil }
            // Sessions older than the 30-day cache keep their glucose in the archive: the average and
            // change must come from the same values as the session's chart.
            if sessionGlucoseArchives.contains(where: { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }),
               let archived = ActivityAnalyzer.summary(for: group, glucoseSamples: fiveMinuteGlucose(for: summary)) {
                summary = archived
            }
            let key = sessionKey(summary.startedAt)
            summary.customName = names[key]
            if let archive = hrv[key] {
                summary.previousNightHRV = archive.previousNight ?? summary.previousNightHRV
                summary.initialHRV = archive.initial ?? summary.initialHRV
                summary.finalHRV = archive.final ?? summary.finalHRV
                summary.averageHRV = archive.average ?? summary.averageHRV
            }
            return summary
        }.sorted { $0.startedAt > $1.startedAt }
    }

    private func archiveGlucoseForKnownSessions(from candidates: [StoredGlucoseSample]) {
        guard let first = candidates.map(\.timestamp).min(), let latest = candidates.map(\.timestamp).max() else { return }
        var changed = false
        for group in groupedSamples {
            // No reading falls in this session's window: skip it before computing its summary.
            guard let firstSample = group.first, let last = group.last,
                  last.timestamp.addingTimeInterval(60 * 60) >= first,
                  firstSample.timestamp.addingTimeInterval(-15 * 60) <= latest,
                  let summary = ActivityAnalyzer.summary(for: group) else { continue }
            let end = last.timestamp.addingTimeInterval(60 * 60)
            let matching = candidates.filter {
                $0.timestamp >= summary.startedAt && $0.timestamp <= end
            }
            guard !matching.isEmpty else { continue }
            if let index = sessionGlucoseArchives.firstIndex(where: {
                abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1
            }) {
                let merged = Self.deduplicatedGlucose(sessionGlucoseArchives[index].samples + matching)
                if merged != sessionGlucoseArchives[index].samples {
                    sessionGlucoseArchives[index].samples = merged
                    changed = true
                }
            } else {
                sessionGlucoseArchives.append(SessionGlucoseArchive(
                    sessionStart: summary.startedAt,
                    samples: Self.deduplicatedGlucose(matching)
                ))
                changed = true
            }
        }
        if changed {
            sessionFiveMinuteGlucose.removeAll(keepingCapacity: true)
            persistSessionGlucose()
        }
    }

    func sessionsOlderThanThreeMonths(now: Date = Date()) -> [ActivitySummary] {
        let cutoff = Calendar.current.date(byAdding: .month, value: -3, to: now)
            ?? now.addingTimeInterval(-90 * 24 * 60 * 60)
        return summaries.filter { $0.startedAt < cutoff }
    }

    func deleteSessionsOlderThanThreeMonths(now: Date = Date()) {
        let expired = sessionsOlderThanThreeMonths(now: now)
        for summary in expired { delete(summary) }
    }

    private func metadataName(for start: Date) -> String? {
        sessionMetadata.first { abs($0.sessionStart.timeIntervalSince(start)) < 1 }?.customName
    }

    private func persistMetadata() { Self.save(sessionMetadata, to: Self.metadataStorageURL) }

    private func iso(_ date: Date) -> String { date.formatted(.iso8601) }
    private func optional<T>(_ value: T?) -> String { value.map { String(describing: $0) } ?? "" }
    private func csvCell(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}

private extension JSONEncoder {
    static var export: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    /// The app's own store files: same dates, no indentation (they are rewritten every minute).
    static var store: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

private extension JSONDecoder {
    static var export: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
