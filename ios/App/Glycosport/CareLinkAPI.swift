import Foundation

struct GlucoseSample: Equatable, Sendable {
    let timestamp: Date
    let glucose: Int
}

struct CareLinkSnapshot: Sendable {
    let reading: GlucoseReading
    let history: [GlucoseSample]
    let metrics: CareLinkMetrics
}

struct CareLinkMetrics: Equatable, Sendable {
    let activeInsulin: Double?
    let temporaryTargetMinutes: Int?
    let timeInRange: Double?
    let aboveRange: Double?
    let belowRange: Double?
    let averageGlucose: Double?
    let reservoirUnits: Double?
    let pumpBatteryLevel: Double?
    let sensorState: String?
    let sensorBatteryLevel: Double?
    let sensorRemainingMinutes: Int?
    let nextCalibrationMinutes: Int?
    let sensorCalibrationFree: Bool?
    let sensorInRange: Bool?
    let lastMedicalDeviceUpdate: Date?
    let lastConduitUpdate: Date?
    let pumpCommunicationState: String?
    let conduitInRange: Bool?
    let medicalDeviceInRange: Bool?
}

enum CareLinkAPI {
    /// Interprets a periodic CareLink payload. Returned by CareLink Connect.
    static func snapshot(from data: Data, now: Date = Date()) throws -> CareLinkSnapshot {
        let reading: GlucoseReading
        do {
            reading = try CareLinkReadingParser.parse(data, receivedAt: now)
        } catch CareLinkAPIError.invalidResponse {
            if CareLinkReadingParser.hasNoSensorValue(data) { throw CareLinkAPIError.noSensorReading }
            throw CareLinkAPIError.invalidReading(CareLinkReadingParser.payloadDiagnostic(data))
        }
        return CareLinkSnapshot(
            reading: reading,
            // Keep every historical sample exposed by the periodic endpoint for
            // delayed Garmin-session reconciliation. The dashboard still limits
            // its chart to 12/24 h and the Garmin payload keeps only 12 points.
            history: CareLinkReadingParser.history(data, now: now, hours: 30 * 24, limit: 30 * 288),
            metrics: CareLinkReadingParser.metrics(data)
        )
    }
}

final class CareLinkAuthTrace: @unchecked Sendable {
    static let shared = CareLinkAuthTrace()
    private let lock = NSLock()
    private var entry: (date: Date, text: String)?

    func record(_ text: String) {
        lock.lock(); defer { lock.unlock() }
        entry = (Date(), text)
    }

    /// The most recent failure, if it happened within `window` seconds.
    func latest(within window: TimeInterval = 120, now: Date = Date()) -> String? {
        lock.lock(); defer { lock.unlock() }
        guard let entry, now.timeIntervalSince(entry.date) <= window else { return nil }
        return entry.text
    }

    /// Host and path with long digit runs (possible identifiers) masked.
    static func endpoint(_ url: URL) -> String {
        let path = url.path.replacingOccurrences(of: #"\d{5,}"#, with: "…", options: .regularExpression)
        return (url.host ?? "") + path
    }
}

enum CareLinkAPIError: Error, Equatable {
    case authenticationRequired, unavailable, invalidResponse
    case invalidReading(String)
    /// CareLink answered normally but holds no sensor value: a sensor change or warm-up, or the
    /// pump disconnected from MiniMed Mobile (seen 23 Oct after a sensor change).
    case noSensorReading
    case http(Int)
}

enum CareLinkReadingParser {
    static func parse(_ data: Data, receivedAt: Date) throws -> GlucoseReading {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let glucose = glucoseValue(in: root), glucose > 0,
              let sourceDate = sourceDate(in: root) else { throw CareLinkAPIError.invalidResponse }
        // A reading cannot be newer than this phone's clock, nor newer than
        // CareLink's own record of the latest upload. Clamping such a value to
        // "now" would present an old reading as fresh (for example a pump
        // local time read as UTC), so it is rejected instead.
        let tolerance = FreshnessPolicy.clockSkewTolerance
        let serverTime = latestServerTime(in: root)
        if sourceDate > receivedAt.addingTimeInterval(tolerance) ||
            serverTime.map({ sourceDate > $0.addingTimeInterval(tolerance) }) == true {
            throw CareLinkAPIError.invalidReading(
                timestampDiagnostic(sourceDate: sourceDate, serverTime: serverTime, receivedAt: receivedAt)
            )
        }
        let safeDate = min(sourceDate, receivedAt)
        let freshness = FreshnessPolicy.standard.classify(sourceTimestamp: safeDate, now: receivedAt)
        return try GlucoseReading(
            glucose: glucose,
            unit: unit(in: root),
            trend: trend(in: root),
            sourceTimestamp: safeDate,
            receivedTimestamp: receivedAt,
            status: freshness == .recent ? .ok : .delayed
        )
    }

    private static func latestServerTime(in root: [String: Any]) -> Date? {
        [
            serverDate(root["lastMedicalDeviceDataUpdateServerTime"]),
            serverDate(root["lastConduitUpdateServerTime"]),
            serverDate(root["lastConduitUpdateServerDateTime"])
        ].compactMap { $0 }.max()
    }

    /// Offsets only; never values or identifiers. Lets a real response reveal
    /// whether CareLink timestamps carry a wrong time zone.
    private static func timestampDiagnostic(sourceDate: Date, serverTime: Date?, receivedAt: Date) -> String {
        let phoneOffset = Int(sourceDate.timeIntervalSince(receivedAt))
        let serverOffset = serverTime.map { String(Int(sourceDate.timeIntervalSince($0))) } ?? "absent"
        return "horaLecturaFutura: respecteIPhone=\(phoneOffset)s, respecteServidor=\(serverOffset)s"
    }

    /// CareLink reports sensor glucose in mg/dL. Values below 30 cannot be a
    /// sensor mg/dL reading (the sensor floor is 40), so with mmol/L selected
    /// they are converted defensively instead of being mislabelled.
    private static func mgdl(_ value: Double, in root: [String: Any]) -> Int {
        if value < 30, unit(in: root) == .mmol {
            return Int((value * GlucoseReading.mgdlPerMmol).rounded())
        }
        return Int(value.rounded())
    }

    static func history(_ data: Data, now: Date, hours: Int = 24, limit: Int = 288) -> [GlucoseSample] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let values = root["sgs"] as? [[String: Any]] else { return [] }
        let oldest = now.addingTimeInterval(-TimeInterval(max(1, hours) * 60 * 60))
        // In the hour that repeats when summer time ends, a reading that would go back in time
        // belongs to the second pass of that hour. Only for a list that runs oldest first.
        let dated = values.compactMap(sampleDate)
        let ascending = (dated.first ?? .distantPast) <= (dated.last ?? .distantPast)
        var previous: Date?
        return values.compactMap { item -> GlucoseSample? in
            guard let value = number(item["sg"]), value > 0,
                  var timestamp = sampleDate(item) else { return nil }
            if ascending, let last = previous, timestamp < last,
               let later = repeatedHourLater(timestamp, timeZone: pumpTimeZone), later > last {
                timestamp = later
            }
            previous = timestamp
            guard timestamp >= oldest,
                  timestamp <= now.addingTimeInterval(60) else { return nil }
            return GlucoseSample(timestamp: timestamp, glucose: mgdl(value, in: root))
        }
        .sorted { $0.timestamp < $1.timestamp }
        .suffix(limit)
    }

    static func payloadDiagnostic(_ data: Data) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "arrel=no-diccionari"
        }
        let last = root["lastSG"] as? [String: Any]
        let samples = root["sgs"] as? [[String: Any]]
        let positiveSamples = samples?.filter { (number($0["sg"]) ?? 0) > 0 }.count ?? 0
        let datedSamples = samples?.filter { sampleDate($0) != nil }.count ?? 0
        return [
            "lastSG=\(typeName(root["lastSG"]))",
            "lastSG.sg=\(typeName(last?["sg"]))",
            "sgPositiva=\((number(last?["sg"]) ?? 0) > 0)",
            "lastSG.datetime=\(typeName(last?["datetime"]))",
            "lastSG.camps=\(last.map { $0.keys.sorted().joined(separator: "|") } ?? "absent")",
            "dataLastSG=\(last.flatMap(sampleDate) != nil)",
            "dataSensor=\(date(root["lastSensorTS"]) != nil)",
            "sgs=\(samples?.count ?? 0)",
            "sgsPositives=\(positiveSamples)",
            "sgsAmbData=\(datedSamples)"
        ].joined(separator: ", ")
    }

    static func metrics(_ data: Data) -> CareLinkMetrics {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return CareLinkMetrics(
                activeInsulin: nil, temporaryTargetMinutes: nil, timeInRange: nil,
                aboveRange: nil, belowRange: nil, averageGlucose: nil,
                reservoirUnits: nil, pumpBatteryLevel: nil,
                sensorState: nil, sensorBatteryLevel: nil,
                sensorRemainingMinutes: nil, nextCalibrationMinutes: nil,
                sensorCalibrationFree: nil, sensorInRange: nil,
                lastMedicalDeviceUpdate: nil, lastConduitUpdate: nil,
                pumpCommunicationState: nil, conduitInRange: nil, medicalDeviceInRange: nil
            )
        }
        let activeInsulin = (root["activeInsulin"] as? [String: Any]).flatMap { number($0["amount"]) }
        let durationHours = number(root["sensorDurationHours"]).map(Int.init)
        let durationMinutes = number(root["sensorDurationMinutes"]).map(Int.init)
        // Some responses expose total minutes; others expose only the minute component.
        let rawSensorDuration: Int
        if let durationHours, let durationMinutes {
            rawSensorDuration = durationMinutes >= durationHours * 60
                ? durationMinutes
                : durationHours * 60 + durationMinutes
        } else {
            rawSensorDuration = durationMinutes ?? durationHours.map { $0 * 60 } ?? 0
        }
        // CareLink already reports the remaining sensor life, matching MiniMed Mobile.
        let sensorRemaining = rawSensorDuration >= 0 && rawSensorDuration < 65_535
            ? rawSensorDuration
            : nil
        let rawCalibration = number(root["timeToNextCalibrationMinutes"]).map(Int.init)
            ?? number(root["timeToNextCalibHours"]).map { Int($0 * 60) }
        let calibration = rawCalibration.flatMap { $0 >= 0 && $0 <= 1_440 ? $0 : nil }
        let rawBattery = number(root["gstBatteryLevel"]) ?? number(root["conduitBatteryLevel"])
        let battery = rawBattery.flatMap { $0 >= 0 && $0 <= 100 ? $0 : nil }
        return CareLinkMetrics(
            activeInsulin: activeInsulin,
            temporaryTargetMinutes: temporaryTargetMinutes(in: root),
            timeInRange: number(root["timeInRange"]),
            aboveRange: number(root["aboveHyperLimit"]),
            belowRange: number(root["belowHypoLimit"]),
            averageGlucose: number(root["averageSGFloat"]) ?? number(root["averageSG"]),
            reservoirUnits: number(root["reservoirRemainingUnits"]) ?? number(root["reservoirAmount"]),
            pumpBatteryLevel: number(root["medicalDeviceBatteryLevelPercent"]),
            sensorState: normalizedSensorState(root["sensorState"] as? String),
            sensorBatteryLevel: battery,
            sensorRemainingMinutes: sensorRemaining,
            nextCalibrationMinutes: calibration,
            sensorCalibrationFree: bool(root["calFreeSensor"]),
            sensorInRange: bool(root["conduitSensorInRange"]),
            lastMedicalDeviceUpdate: serverDate(root["lastMedicalDeviceDataUpdateServerTime"])
                ?? serverDate(root["lastConduitUpdateServerDateTime"]),
            lastConduitUpdate: serverDate(root["lastConduitUpdateServerTime"])
                ?? date(root["lastConduitDateTime"]),
            pumpCommunicationState: root["pumpCommunicationState"] as? String,
            conduitInRange: bool(root["conduitInRange"]),
            medicalDeviceInRange: bool(root["conduitMedicalDeviceInRange"])
        )
    }

    private static func normalizedSensorState(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        if value.uppercased() == "NO_ERROR_MESSAGE" { return "OK" }
        if value.uppercased() == "ERROR_MESSAGE" { return "ERROR" }
        return value
    }

    private static func temporaryTargetMinutes(in root: [String: Any]) -> Int? {
        for key in ["tempTargetRemainingMinutes", "temporaryTargetRemainingMinutes", "tempTargetDuration", "temporaryTargetDuration"] {
            if let value = number(root[key]), value >= 0 { return Int(value) }
        }
        guard let banners = root["pumpBannerState"] as? [[String: Any]] else { return nil }
        for banner in banners {
            let description = banner.values.compactMap { $0 as? String }.joined(separator: " ").uppercased()
            guard description.contains("TEMP") && (description.contains("TARGET") || description.contains("OBJECT")) else { continue }
            for key in ["remainingDuration", "duration", "minutesRemaining", "timeRemaining"] {
                if let value = number(banner[key]), value >= 0 { return Int(value) }
            }
        }
        return nil
    }

    /// A well-formed CareLink answer whose latest sensor value is empty or zero.
    static func hasNoSensorValue(_ data: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["lastSG"] is [String: Any] else { return false }
        return glucoseValue(in: root) == nil
    }

    private static func glucoseValue(in root: [String: Any]) -> Int? {
        if let last = root["lastSG"] as? [String: Any],
           let value = number(last["sg"]), value > 0,
           sampleDate(last) != nil {
            return mgdl(value, in: root)
        }
        if let values = root["sgs"] as? [[String: Any]],
           let latest = values.filter({
               (number($0["sg"]) ?? 0) > 0 && sampleDate($0) != nil
           }).max(by: {
               sampleDate($0)! < sampleDate($1)!
           }),
           let value = number(latest["sg"]) { return mgdl(value, in: root) }
        return nil
    }

    private static func sourceDate(in root: [String: Any]) -> Date? {
        if let last = root["lastSG"] as? [String: Any],
           (number(last["sg"]) ?? 0) > 0,
           let value = sampleDate(last) {
            return value
        }
        if let values = root["sgs"] as? [[String: Any]],
           let latest = values.filter({ (number($0["sg"]) ?? 0) > 0 })
            .compactMap({ sampleDate($0) }).max() {
            return latest
        }
        if let value = date(root["lastSensorTS"]) { return value }
        return nil
    }

    private static func unit(in root: [String: Any]) -> GlucoseReading.Unit {
        ((root["bgUnits"] as? String)?.lowercased().contains("mmol") == true) ? .mmol : .mgdl
    }

    private static func trend(in root: [String: Any]) -> GlucoseReading.Trend {
        let raw = ((root["lastSGTrend"] as? String) ?? "").uppercased()
            .replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
        return switch raw {
        case "UPFAST", "UPDOUBLE", "DOUBLEUP": .doubleUp
        case "UP": .up
        case "UPSLOW", "UPRIGHT": .upRight
        case "FLAT", "NONE", "STABLE": .flat
        case "DOWNSLOW", "DOWNRIGHT": .downRight
        case "DOWN": .down
        case "DOWNFAST", "DOWNDOUBLE", "DOUBLEDOWN": .doubleDown
        default: .unknown
        }
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String {
            return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func typeName(_ value: Any?) -> String {
        guard let value else { return "absent" }
        if value is NSNull { return "null" }
        if value is NSNumber { return "nombre" }
        if value is String { return "text" }
        if value is [String: Any] { return "diccionari" }
        if value is [Any] { return "array" }
        return "altre"
    }

    private static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        if let value = value as? String {
            if value.caseInsensitiveCompare("true") == .orderedSame { return true }
            if value.caseInsensitiveCompare("false") == .orderedSame { return false }
        }
        return nil
    }

    /// Time zone of the pump's clock. The pump is set to local time, so the
    /// phone's zone is used; tests override it.
    @TaskLocal static var pumpTimeZone: TimeZone = .current

    /// `…ServerTime` fields are stamped by CareLink itself in real UTC,
    /// whether they arrive as epoch numbers or ISO 8601 text.
    private static func serverDate(_ value: Any?) -> Date? {
        if let number = number(value) {
            return Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1000 : number)
        }
        guard let string = value as? String else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    /// A reading's own time. The patient endpoint names it `datetime`;
    /// CareLink Connect uses `timestamp`.
    private static func sampleDate(_ item: [String: Any]) -> Date? {
        for key in ["datetime", "timestamp", "dateTime"] {
            if let value = date(item[key]) { return value }
        }
        return nil
    }

    private static func date(_ value: Any?) -> Date? {
        // Numeric fields (`…ServerTime`, epoch seconds or ms) are real UTC.
        if let number = number(value) {
            return Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1000 : number)
        }
        guard let string = value as? String else { return nil }
        return pumpClockDate(string, timeZone: pumpTimeZone)
    }

    /// Text timestamps (`lastSG.datetime`, `sgs[].datetime`) carry the pump's
    /// wall-clock time with a UTC suffix: a Spanish summer reading taken at
    /// 16:30 arrives as "16:30Z", two hours in the future (confirmed on a real
    /// response: +7107 s vs the iPhone, +7149 s vs CareLink's upload time).
    /// The printed wall clock is read in the pump's time zone and any suffix
    /// is ignored. If Medtronic ever sends true UTC instead, readings would
    /// look older, never fresher, and the checks in `parse` still apply.
    static func pumpClockDate(_ string: String, timeZone: TimeZone) -> Date? {
        let wallClock = string.replacingOccurrences(
            of: #"(Z|[+-]\d{2}:?\d{2})$"#, with: "", options: .regularExpression
        )
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: wallClock) {
                // When summer time ends, one wall-clock hour happens twice. Take the earlier
                // instant: a reading may then look an hour older, never an hour fresher.
                let earlier = date.addingTimeInterval(-3600)
                return formatter.string(from: earlier) == formatter.string(from: date) ? earlier : date
            }
        }
        return nil
    }

    /// The second instant with the same wall-clock time, if `date` falls in the hour that
    /// repeats when summer time ends (as returned by `pumpClockDate`).
    static func repeatedHourLater(_ date: Date, timeZone: TimeZone) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let later = date.addingTimeInterval(3600)
        return formatter.string(from: later) == formatter.string(from: date) ? later : nil
    }
}
