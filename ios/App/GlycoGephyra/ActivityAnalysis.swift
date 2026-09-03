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

struct ActivityExport: Codable, Equatable {
    let version: Int
    let activitySamples: [GarminActivitySample]
    let glucoseSamples: [StoredGlucoseSample]
    let sessions: [ExportedActivitySession]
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

enum SessionHRVCalculator {
    static func values(
        samples: [(date: Date, milliseconds: Double)],
        start: Date,
        end: Date,
        calendar: Calendar = .current
    ) -> SessionHRVArchive {
        let startOfDay = calendar.startOfDay(for: start)
        let previousEvening = calendar.date(byAdding: .hour, value: -6, to: startOfDay)!
        let night = samples.filter { $0.date >= previousEvening && $0.date < start }
        let during = samples.filter { $0.date >= start && $0.date <= end }
        return SessionHRVArchive(
            sessionStart: start,
            previousNight: average(night.map(\.milliseconds)),
            initial: nearest(samples, to: start, maximumDistance: 30 * 60)?.milliseconds,
            final: nearest(samples, to: end, maximumDistance: 30 * 60)?.milliseconds,
            average: average(during.map(\.milliseconds)),
            updatedAt: Date()
        )
    }

    private static func nearest(
        _ samples: [(date: Date, milliseconds: Double)],
        to date: Date,
        maximumDistance: TimeInterval
    ) -> (date: Date, milliseconds: Double)? {
        samples.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
            .flatMap { abs($0.date.timeIntervalSince(date)) <= maximumDistance ? $0 : nil }
    }

    private static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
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

        // A stop-state sample may lose startTime. elapsedTime excludes pauses,
        // so timestamp-elapsed can be far from the real start. Attach it to the
        // most recent explicit start only when its elapsed duration fits inside
        // that activity's wall-clock window.
        let elapsed = TimeInterval(sample.elapsedMilliseconds) / 1_000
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

@MainActor
final class ActivityLog: ObservableObject {
    @Published private(set) var samples: [GarminActivitySample] = []
    @Published private(set) var glucoseSamples: [StoredGlucoseSample] = []
    var currentSummary: ActivitySummary? {
        ActivityAnalyzer.summary(for: currentActivitySamples, glucoseSamples: Self.fiveMinuteGlucose(glucoseSamples))
    }
    var summaries: [ActivitySummary] {
        ActivitySessionGrouper.groups(samples)
        .compactMap { group -> ActivitySummary? in
            guard var summary = ActivityAnalyzer.summary(
                for: group,
                glucoseSamples: Self.fiveMinuteGlucose(glucoseSamples)
            ) else { return nil }
            summary.customName = metadataName(for: summary.startedAt)
            if let hrv = hrvArchive(for: summary.startedAt) {
                summary.previousNightHRV = hrv.previousNight ?? summary.previousNightHRV
                summary.initialHRV = hrv.initial ?? summary.initialHRV
                summary.finalHRV = hrv.final ?? summary.finalHRV
                summary.averageHRV = hrv.average ?? summary.averageHRV
            }
            return summary
        }
        .sorted { $0.startedAt > $1.startedAt }
    }
    func recentSummaries(now: Date = Date()) -> [ActivitySummary] {
        summaries.filter { $0.startedAt >= now.addingTimeInterval(-48 * 60 * 60) }
    }

    func needsGlucoseReconciliation(now: Date = Date(), withinHours hours: Int = 30 * 24) -> Bool {
        let oldest = now.addingTimeInterval(-TimeInterval(hours * 60 * 60))
        return summaries.contains { summary in
            summary.startedAt >= oldest && glucoseDuring(summary).isEmpty
        }
    }

    private let defaultsKey = "garmin.activity.samples.v1"
    private static let filename = "glycogephyra-activity-samples-v1.json"
    private static let glucoseFilename = "glycogephyra-glucose-samples-v1.json"
    private static let metadataFilename = "glycogephyra-session-metadata-v1.json"
    private static let sessionGlucoseFilename = "glycogephyra-session-glucose-v1.json"
    private static let sessionHRVFilename = "glycogephyra-session-hrv-v1.json"
    private var sessionMetadata: [ActivitySessionMetadata] = []
    private var sessionGlucoseArchives: [SessionGlucoseArchive] = []
    private var sessionHRVArchives: [SessionHRVArchive] = []

    init() {
        if let data = try? Data(contentsOf: Self.storageURL),
           let stored = try? JSONDecoder.export.decode([GarminActivitySample].self, from: data) {
            samples = stored
        } else if let data = UserDefaults.standard.data(forKey: defaultsKey),
                  let stored = try? JSONDecoder().decode([GarminActivitySample].self, from: data) {
            samples = stored
            persist()
            UserDefaults.standard.removeObject(forKey: defaultsKey)
        }
        if let data = try? Data(contentsOf: Self.glucoseStorageURL),
           let stored = try? JSONDecoder.export.decode([StoredGlucoseSample].self, from: data) {
            glucoseSamples = Self.deduplicatedGlucose(stored)
            if glucoseSamples.count != stored.count { persistGlucose() }
        }
        if let data = try? Data(contentsOf: Self.metadataStorageURL),
           let stored = try? JSONDecoder.export.decode([ActivitySessionMetadata].self, from: data) {
            sessionMetadata = stored
        }
        if let data = try? Data(contentsOf: Self.sessionGlucoseStorageURL),
           let stored = try? JSONDecoder.export.decode([SessionGlucoseArchive].self, from: data) {
            sessionGlucoseArchives = stored
        }
        if let data = try? Data(contentsOf: Self.sessionHRVStorageURL),
           let stored = try? JSONDecoder.export.decode([SessionHRVArchive].self, from: data) {
            sessionHRVArchives = stored
        }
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
        persistGlucose()
        archiveGlucoseForKnownSessions(from: Array(byTimestamp.values))
    }

    static func deduplicatedGlucose(_ samples: [StoredGlucoseSample]) -> [StoredGlucoseSample] {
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
        return Self.fiveMinuteGlucose(sessionAndCachedGlucose(for: summary).filter {
            $0.timestamp > end && $0.timestamp <= limit
        })
    }

    func glucoseDuring(_ summary: ActivitySummary) -> [StoredGlucoseSample] {
        let activitySamples = samples(for: summary)
        guard let first = activitySamples.first, let end = activitySamples.last?.timestamp else { return [] }
        let start = first.startTimestamp ?? first.timestamp
        return Self.fiveMinuteGlucose(sessionAndCachedGlucose(for: summary).filter {
            $0.timestamp >= start && $0.timestamp <= end
        })
    }

    func endDate(for summary: ActivitySummary) -> Date {
        samples(for: summary).map(\.timestamp).max() ?? summary.startedAt
    }

    func storeHRV(_ archive: SessionHRVArchive) {
        sessionHRVArchives.removeAll { abs($0.sessionStart.timeIntervalSince(archive.sessionStart)) < 1 }
        sessionHRVArchives.append(archive)
        persistSessionHRV()
        objectWillChange.send()
    }

    func rename(_ summary: ActivitySummary, to name: String) {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
        sessionMetadata.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        if !normalized.isEmpty {
            sessionMetadata.append(ActivitySessionMetadata(sessionStart: summary.startedAt, customName: normalized))
        }
        persistMetadata()
        objectWillChange.send()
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
        persist()
        archiveGlucoseForKnownSessions(from: glucoseSamples)
    }

    func samples(for summary: ActivitySummary) -> [GarminActivitySample] {
        ActivitySessionGrouper.groups(samples).first { group in
            guard let groupSummary = ActivityAnalyzer.summary(for: group) else { return false }
            return abs(groupSummary.startedAt.timeIntervalSince(summary.startedAt)) < 1
        } ?? []
    }

    func delete(_ summary: ActivitySummary) {
        let deletedSamples = samples(for: summary)
        let deletedEnd = deletedSamples.last?.timestamp
        let deletedIDs = Set(deletedSamples.map(\.id))
        samples.removeAll { deletedIDs.contains($0.id) }
        persist()
        sessionMetadata.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        persistMetadata()
        sessionGlucoseArchives.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        persistSessionGlucose()
        sessionHRVArchives.removeAll { abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1 }
        persistSessionHRV()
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
            persistGlucose()
        }
    }

    func csv() -> String {
        let header = "session_name,session_start,session_end,hrv_previous_night_ms,hrv_initial_rmssd_ms,hrv_final_rmssd_ms,hrv_average_rmssd_ms,timestamp,elapsed_minutes,sport,subsport,classification,heart_rate,heart_rate_zone,power,speed,distance,calories,altitude,total_ascent,temperature,latitude,longitude,glucose,glucose_timestamp,temporary_target_remaining_minutes"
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
                    csvCell(summary.activityName), iso(summary.startedAt), iso(sessionEnd),
                    optional(summary.previousNightHRV), optional(summary.initialHRV),
                    optional(summary.finalHRV), optional(summary.averageHRV), iso(sample.timestamp),
                    String(format: "%.2f", Double(sample.elapsedMilliseconds) / 60_000),
                    optional(sample.sport), optional(sample.subSport), summary.classification.rawValue,
                    optional(sample.heartRate), optional(sample.heartRateZone), optional(sample.power), optional(sample.speed),
                    optional(sample.distance), optional(sample.calories), optional(sample.altitude), optional(sample.totalAscent),
                    optional(sample.temperature), optional(sample.latitude),
                    optional(sample.longitude), optional(exportedGlucose), exportedGlucoseTimestamp.map(iso) ?? "",
                    optional(sample.temporaryTargetMinutes)
                ].joined(separator: ",")
            }
        }
        return ([header] + rows).joined(separator: "\n")
    }

    func jsonData() -> Data {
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
        let export = ActivityExport(
            version: 4,
            activitySamples: activitySamples,
            glucoseSamples: archivedAndCached,
            sessions: exportedSessions
        )
        return (try? JSONEncoder.export.encode(export)) ?? Data("{}".utf8)
    }

    private var currentActivitySamples: [GarminActivitySample] {
        guard let last = samples.last else { return [] }
        return ActivitySessionGrouper.groups(samples).first { group in
            group.contains { $0.id == last.id }
        } ?? []
    }

    private func integer(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        return (value as? NSNumber)?.intValue
    }

    private func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        return (value as? NSNumber)?.doubleValue
    }

    private func persist() {
        guard let data = try? JSONEncoder.export.encode(samples) else { return }
        try? FileManager.default.createDirectory(at: Self.storageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.storageURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func hrvArchive(for start: Date) -> SessionHRVArchive? {
        sessionHRVArchives.first { abs($0.sessionStart.timeIntervalSince(start)) < 1 }
    }

    private func persistSessionHRV() {
        guard let data = try? JSONEncoder.export.encode(sessionHRVArchives) else { return }
        try? FileManager.default.createDirectory(at: Self.sessionHRVStorageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.sessionHRVStorageURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private static var sessionHRVStorageURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent(sessionHRVFilename)
    }

    private static var storageURL: URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return directory.appendingPathComponent("GlycoGephyra", isDirectory: true).appendingPathComponent(filename)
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

    private func persistGlucose() {
        guard let data = try? JSONEncoder.export.encode(glucoseSamples) else { return }
        try? FileManager.default.createDirectory(at: Self.glucoseStorageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.glucoseStorageURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func persistSessionGlucose() {
        guard let data = try? JSONEncoder.export.encode(sessionGlucoseArchives) else { return }
        try? FileManager.default.createDirectory(
            at: Self.sessionGlucoseStorageURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(
            to: Self.sessionGlucoseStorageURL,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    private func sessionAndCachedGlucose(for summary: ActivitySummary) -> [StoredGlucoseSample] {
        let archived = sessionGlucoseArchives.first {
            abs($0.sessionStart.timeIntervalSince(summary.startedAt)) < 1
        }?.samples ?? []
        return Self.deduplicatedGlucose(archived + glucoseSamples)
    }

    private func archiveGlucoseForKnownSessions(from candidates: [StoredGlucoseSample]) {
        var changed = false
        for group in ActivitySessionGrouper.groups(samples) {
            guard let summary = ActivityAnalyzer.summary(for: group),
                  let last = group.last else { continue }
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
        if changed { persistSessionGlucose() }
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

    private func persistMetadata() {
        guard let data = try? JSONEncoder.export.encode(sessionMetadata) else { return }
        try? FileManager.default.createDirectory(at: Self.metadataStorageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.metadataStorageURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func iso(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }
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
}

private extension JSONDecoder {
    static var export: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
