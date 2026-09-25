import Foundation

public struct GlucoseReading: Codable, Equatable, Sendable {
    public static let schemaVersion = 1

    public enum Unit: String, Codable, Sendable { case mgdl, mmol }
    public enum Trend: String, Codable, Sendable {
        case doubleUp, up, upRight, flat, downRight, down, doubleDown, unknown
    }
    public enum SourceStatus: String, Codable, Sendable {
        case ok, delayed, authError, unavailable
    }

    public let version: Int
    /// Always mg/dL, as CareLink reports sensor glucose.
    public let glucose: Int
    /// The user's display preference. Values are converted only for display.
    public let unit: Unit
    public let trend: Trend
    public let sourceTimestamp: Date
    public let receivedTimestamp: Date
    public let status: SourceStatus

    public init(
        version: Int = schemaVersion,
        glucose: Int,
        unit: Unit,
        trend: Trend,
        sourceTimestamp: Date,
        receivedTimestamp: Date,
        status: SourceStatus
    ) throws {
        guard version == Self.schemaVersion else { throw ValidationError.unsupportedVersion(version) }
        guard glucose > 0 else { throw ValidationError.invalidGlucose }
        guard receivedTimestamp >= sourceTimestamp else { throw ValidationError.invalidTimestamps }
        self.version = version
        self.glucose = glucose
        self.unit = unit
        self.trend = trend
        self.sourceTimestamp = sourceTimestamp
        self.receivedTimestamp = receivedTimestamp
        self.status = status
    }

    public enum ValidationError: Error, Equatable {
        case unsupportedVersion(Int)
        case invalidGlucose
        case invalidTimestamps
    }

    enum CodingKeys: String, CodingKey {
        case version = "v"
        case glucose = "sg"
        case unit, trend
        case sourceTimestamp = "ts"
        case receivedTimestamp = "received"
        case status
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let version = try values.decode(Int.self, forKey: .version)
        let glucose = try values.decode(Int.self, forKey: .glucose)
        let unit = try values.decode(Unit.self, forKey: .unit)
        let trend = try values.decode(Trend.self, forKey: .trend)
        let sourceTimestamp = Date(timeIntervalSince1970: try values.decode(TimeInterval.self, forKey: .sourceTimestamp))
        let receivedTimestamp = Date(timeIntervalSince1970: try values.decode(TimeInterval.self, forKey: .receivedTimestamp))
        let status = try values.decode(SourceStatus.self, forKey: .status)
        try self.init(
            version: version,
            glucose: glucose,
            unit: unit,
            trend: trend,
            sourceTimestamp: sourceTimestamp,
            receivedTimestamp: receivedTimestamp,
            status: status
        )
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(version, forKey: .version)
        try values.encode(glucose, forKey: .glucose)
        try values.encode(unit, forKey: .unit)
        try values.encode(trend, forKey: .trend)
        try values.encode(Int(sourceTimestamp.timeIntervalSince1970), forKey: .sourceTimestamp)
        try values.encode(Int(receivedTimestamp.timeIntervalSince1970), forKey: .receivedTimestamp)
        try values.encode(status, forKey: .status)
    }
}

public extension GlucoseReading {
    static let mgdlPerMmol = 18.016

    /// Glucose formatted in the user's unit: mg/dL as an integer, mmol/L with one decimal.
    static func displayValue(mgdl: Int, unit: Unit) -> String {
        switch unit {
        case .mgdl: String(mgdl)
        case .mmol: String(format: "%.1f", Double(mgdl) / mgdlPerMmol)
        }
    }

    var displayValue: String { Self.displayValue(mgdl: glucose, unit: unit) }

    /// Same reading shown in another unit (the value itself stays mg/dL).
    func withUnit(_ unit: Unit) -> GlucoseReading {
        (try? GlucoseReading(
            version: version, glucose: glucose, unit: unit, trend: trend,
            sourceTimestamp: sourceTimestamp, receivedTimestamp: receivedTimestamp, status: status
        )) ?? self
    }
    var unitLabel: String { unit == .mgdl ? "mg/dL" : "mmol/L" }
}
