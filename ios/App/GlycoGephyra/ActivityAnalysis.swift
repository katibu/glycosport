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
    let temperature: Double?
    let latitude: Double?
    let longitude: Double?
    let glucose: Int?
    let glucoseTimestamp: Date?

    var id: String { "\(Int((startTimestamp ?? timestamp).timeIntervalSince1970))-\(Int(timestamp.timeIntervalSince1970))" }
}

struct ActivitySummary: Equatable {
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

    var activityName: String {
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
    static func summary(for samples: [GarminActivitySample]) -> ActivitySummary? {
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
        } else {
            classification = .insufficientData
            reason = L10n.t("Encara no hi ha prou durada o dades de freqüència cardíaca.", "Todavía no hay suficiente duración o datos de frecuencia cardíaca.", "There is not enough duration or heart-rate data yet.")
        }

        let heartRates = ordered.compactMap(\.heartRate)
        let glucose = ordered.compactMap(\.glucose)
        let initialGlucose = glucose.first
        let latestGlucose = glucose.last
        return ActivitySummary(
            startedAt: first.startTimestamp ?? first.timestamp,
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

@MainActor
final class ActivityLog: ObservableObject {
    @Published private(set) var samples: [GarminActivitySample] = []
    var currentSummary: ActivitySummary? { ActivityAnalyzer.summary(for: currentActivitySamples) }
    var summaries: [ActivitySummary] {
        Dictionary(grouping: samples) { sample in
            Int((sample.startTimestamp ?? sample.timestamp.addingTimeInterval(-TimeInterval(sample.elapsedMilliseconds) / 1_000)).timeIntervalSince1970)
        }
        .values.compactMap(ActivityAnalyzer.summary)
        .sorted { $0.startedAt > $1.startedAt }
    }

    private let defaultsKey = "garmin.activity.samples.v1"
    private let maximumSamples = 1_440

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let stored = try? JSONDecoder().decode([GarminActivitySample].self, from: data) {
            samples = stored
        }
    }

    func append(payload: [String: Any], glucoseReading: GlucoseReading?) {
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
            calories: integer(payload["cal"]), temperature: number(payload["temp"]),
            latitude: number(payload["lat"]), longitude: number(payload["lon"]),
            glucose: freshGlucose?.glucose,
            glucoseTimestamp: freshGlucose?.sourceTimestamp
        )
        if samples.last?.id == sample.id { samples[samples.count - 1] = sample } else { samples.append(sample) }
        if samples.count > maximumSamples { samples.removeFirst(samples.count - maximumSamples) }
        if let data = try? JSONEncoder().encode(samples) { UserDefaults.standard.set(data, forKey: defaultsKey) }
    }

    private var currentActivitySamples: [GarminActivitySample] {
        guard let last = samples.last else { return [] }
        let start = last.startTimestamp ?? last.timestamp.addingTimeInterval(-TimeInterval(last.elapsedMilliseconds) / 1_000)
        return samples.filter { ($0.startTimestamp ?? start) == start || $0.timestamp >= start }
    }

    private func integer(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        return (value as? NSNumber)?.intValue
    }

    private func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        return (value as? NSNumber)?.doubleValue
    }
}
