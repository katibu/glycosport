import Compression
import Foundation
import UniformTypeIdentifiers

/// What Glycosport needs from a Garmin activity FIT file: when it started and
/// the beat-to-beat (R-R) intervals the watch recorded, in milliseconds.
struct FitActivity: Equatable {
    var start: Date?
    var elapsedSeconds: Double?
    var sport: Int?
    var rrIntervalsMs: [Double]
}

enum FitError: Error, Equatable {
    case notFit, truncated, noFitInArchive, unsupportedCompression
}

/// Minimal reader of the Garmin FIT protocol: definition and data messages,
/// compressed timestamp headers and developer fields. Only `session` (18),
/// `record` (20) and `hrv` (78) are interpreted; everything else is skipped.
enum FitFile {
    /// FIT timestamps count seconds from 1989-12-31 00:00:00 UTC.
    static let epochOffset: TimeInterval = 631_065_600

    private struct Field { let number: UInt8; let size: Int; let baseType: UInt8 }
    private struct Definition { let global: UInt16; let bigEndian: Bool; let fields: [Field]; let developerBytes: Int }

    static func parse(_ data: Data) throws -> FitActivity {
        let bytes = [UInt8](data)
        guard bytes.count >= 14, bytes[8...11].elementsEqual(Array(".FIT".utf8)) else { throw FitError.notFit }
        let headerSize = Int(bytes[0])
        let dataSize = Int(UInt32(bytes[4]) | UInt32(bytes[5]) << 8 | UInt32(bytes[6]) << 16 | UInt32(bytes[7]) << 24)
        guard headerSize >= 12, bytes.count >= headerSize + dataSize else { throw FitError.truncated }

        var definitions: [UInt8: Definition] = [:]
        var activity = FitActivity(start: nil, elapsedSeconds: nil, sport: nil, rrIntervalsMs: [])
        var firstRecord: UInt32?
        var index = headerSize
        let end = headerSize + dataSize

        func read(_ count: Int) throws -> ArraySlice<UInt8> {
            guard index + count <= end else { throw FitError.truncated }
            defer { index += count }
            return bytes[index..<(index + count)]
        }

        /// Unsigned integer values per field number; invalid values are dropped.
        func readMessage(_ definition: Definition) throws -> [UInt8: [UInt32]] {
            var values: [UInt8: [UInt32]] = [:]
            for field in definition.fields {
                let raw = Array(try read(field.size))
                let width = baseWidth(field.baseType)
                guard width > 0, field.size % width == 0 else { continue }
                values[field.number] = stride(from: 0, to: field.size, by: width).compactMap { offset in
                    let slice = raw[offset..<(offset + width)]
                    let ordered = definition.bigEndian ? Array(slice) : slice.reversed()
                    let value = ordered.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
                    return value == invalid(width) ? nil : value
                }
            }
            _ = try read(definition.developerBytes)
            return values
        }

        while index < end {
            let header = try read(1).first!
            if header & 0x80 != 0 {
                // Compressed timestamp header: data message of local type 0-3.
                guard let definition = definitions[(header >> 5) & 0x03] else { throw FitError.truncated }
                _ = try readMessage(definition)
                continue
            }
            let local = header & 0x0F
            if header & 0x40 != 0 {
                _ = try read(1)
                let bigEndian = try read(1).first! == 1
                let globalBytes = try read(2)
                let global = bigEndian
                    ? UInt16(globalBytes.first!) << 8 | UInt16(globalBytes.last!)
                    : UInt16(globalBytes.last!) << 8 | UInt16(globalBytes.first!)
                let count = Int(try read(1).first!)
                var fields: [Field] = []
                for _ in 0..<count {
                    let raw = Array(try read(3))
                    fields.append(Field(number: raw[0], size: Int(raw[1]), baseType: raw[2]))
                }
                var developerBytes = 0
                if header & 0x20 != 0 {
                    let developerCount = Int(try read(1).first!)
                    for _ in 0..<developerCount { developerBytes += Int(Array(try read(3))[1]) }
                }
                definitions[local] = Definition(global: global, bigEndian: bigEndian, fields: fields, developerBytes: developerBytes)
            } else {
                guard let definition = definitions[local] else { throw FitError.truncated }
                let values = try readMessage(definition)
                switch definition.global {
                case 18:
                    if let start = values[2]?.first { activity.start = Date(timeIntervalSince1970: TimeInterval(start) + epochOffset) }
                    if let elapsed = values[7]?.first { activity.elapsedSeconds = Double(elapsed) / 1000 }
                    if let sport = values[5]?.first { activity.sport = Int(sport) }
                case 20:
                    if firstRecord == nil, let timestamp = values[253]?.first { firstRecord = timestamp }
                case 78:
                    activity.rrIntervalsMs += (values[0] ?? []).filter { $0 != 0xFFFF }.map(Double.init)
                default:
                    break
                }
            }
        }
        if activity.start == nil, let firstRecord {
            activity.start = Date(timeIntervalSince1970: TimeInterval(firstRecord) + epochOffset)
        }
        return activity
    }

    private static func baseWidth(_ baseType: UInt8) -> Int {
        switch baseType & 0x1F {
        case 0x00, 0x01, 0x02, 0x0A, 0x0D: 1   // enum, sint8, uint8, uint8z, byte
        case 0x03, 0x04, 0x0B: 2               // sint16, uint16, uint16z
        case 0x05, 0x06, 0x0C, 0x08: 4         // sint32, uint32, uint32z, float32
        default: 0                              // strings, 64-bit: not needed
        }
    }

    private static func invalid(_ width: Int) -> UInt32 {
        switch width {
        case 1: 0xFF
        case 2: 0xFFFF
        default: 0xFFFF_FFFF
        }
    }

    static let fitType = UTType(importedAs: "com.garmin.fit", conformingTo: .data)
    static var contentTypes: [UTType] { [fitType, .zip, .data] }

    /// Accepts a .fit file or a .zip (Garmin Connect's "Export original").
    static func activity(from data: Data) throws -> FitActivity {
        if data.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
            return try parse(ZipReader.firstFit(in: data))
        }
        return try parse(data)
    }
}

/// Reads the first .fit entry of a zip archive (stored or deflated).
enum ZipReader {
    static func firstFit(in data: Data) throws -> Data {
        let bytes = [UInt8](data)
        var index = 0
        func u16(_ at: Int) -> Int { Int(bytes[at]) | Int(bytes[at + 1]) << 8 }
        func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
        while index + 30 <= bytes.count, u32(index) == 0x0403_4B50 {
            let method = u16(index + 8)
            let compressedSize = u32(index + 18)
            let size = u32(index + 22)
            let nameLength = u16(index + 26)
            let extraLength = u16(index + 28)
            let nameStart = index + 30
            let name = String(decoding: bytes[nameStart..<(nameStart + nameLength)], as: UTF8.self)
            let payloadStart = nameStart + nameLength + extraLength
            guard payloadStart + compressedSize <= bytes.count else { throw FitError.truncated }
            let payload = Data(bytes[payloadStart..<(payloadStart + compressedSize)])
            if name.lowercased().hasSuffix(".fit") {
                switch method {
                case 0: return payload
                case 8: return try inflate(payload, size: size)
                default: throw FitError.unsupportedCompression
                }
            }
            index = payloadStart + compressedSize
        }
        throw FitError.noFitInArchive
    }

    private static func inflate(_ data: Data, size: Int) throws -> Data {
        var output = Data(count: size)
        let written = output.withUnsafeMutableBytes { destination in
            data.withUnsafeBytes { source in
                // COMPRESSION_ZLIB is raw DEFLATE, the zip method 8 payload.
                compression_decode_buffer(
                    destination.bindMemory(to: UInt8.self).baseAddress!, size,
                    source.bindMemory(to: UInt8.self).baseAddress!, data.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == size else { throw FitError.unsupportedCompression }
        return output
    }
}

/// RMSSD from R-R intervals, with the usual artefact filter.
enum HRVCalculator {
    struct SessionValues: Equatable {
        let initial: Double?
        let final: Double?
        let average: Double?
        let beats: Int
    }

    static let window: Double = 5 * 60 * 1000
    static let minimumBeats = 20

    /// Keeps physiological intervals (300-2000 ms) and drops any beat that
    /// differs from the previous one by more than 20 %.
    static func clean(_ rr: [Double]) -> [Double] {
        var result: [Double] = []
        for value in rr where value >= 300 && value <= 2000 {
            if let last = result.last, abs(value - last) > last * 0.2 { continue }
            result.append(value)
        }
        return result
    }

    static func rmssd(_ rr: [Double]) -> Double? {
        guard rr.count >= 2 else { return nil }
        let squares = zip(rr.dropFirst(), rr).map { ($0 - $1) * ($0 - $1) }
        return (squares.reduce(0, +) / Double(squares.count)).squareRoot()
    }

    /// Initial = first 5 min, final = last 5 min, average = mean of the
    /// consecutive 5-minute windows. Windows with too few beats are ignored.
    static func sessionValues(rr raw: [Double]) -> SessionValues {
        let rr = clean(raw)
        var windows: [[Double]] = [[]]
        var elapsed = 0.0
        for value in rr {
            if elapsed >= window * Double(windows.count) { windows.append([]) }
            windows[windows.count - 1].append(value)
            elapsed += value
        }
        let usable = windows.filter { $0.count >= minimumBeats }.compactMap(rmssd)
        var tail: [Double] = []
        var tailTime = 0.0
        for value in rr.reversed() where tailTime < window { tail.insert(value, at: 0); tailTime += value }
        return SessionValues(
            initial: windows.first.flatMap { $0.count >= minimumBeats ? rmssd($0) : nil },
            final: tail.count >= minimumBeats ? rmssd(tail) : nil,
            average: usable.isEmpty ? nil : usable.reduce(0, +) / Double(usable.count),
            beats: rr.count
        )
    }
}
