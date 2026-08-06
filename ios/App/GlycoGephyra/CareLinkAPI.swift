import Foundation

struct GlucoseSample: Equatable, Sendable {
    let timestamp: Date
    let glucose: Int
}

struct CareLinkSnapshot: Sendable {
    let reading: GlucoseReading
    let history: [GlucoseSample]
    let metrics: CareLinkMetrics
    let availableFieldPaths: [String]
}

struct CareLinkMetrics: Equatable, Sendable {
    let activeInsulin: Double?
    let temporaryTargetMinutes: Int?
    let timeInRange: Double?
    let averageGlucose: Double?
    let sensorState: String?
    let sensorBatteryLevel: Double?
    let sensorRemainingMinutes: Int?
    let nextCalibrationMinutes: Int?
    let sensorInRange: Bool?
}

struct CareLinkAPI {
    let token: String

    func latestReading(now: Date = Date()) async throws -> GlucoseReading {
        try await latestSnapshot(now: now).reading
    }

    func latestSnapshot(now: Date = Date()) async throws -> CareLinkSnapshot {
        async let profileRequest = request(path: "/patient/users/me/profile")
        async let userRequest = request(path: "/patient/users/me")
        async let settingsRequest = request(path: "/patient/countries/es/settings?language=es")
        let (profileData, userData, settingsData) = try await (profileRequest, userRequest, settingsRequest)
        let profile = try JSONDecoder().decode(Profile.self, from: profileData)
        guard let user = try JSONSerialization.jsonObject(with: userData) as? [String: Any],
              let rawRole = user["role"] as? String,
              let patientID = identifier(user["id"]),
              let settings = try JSONSerialization.jsonObject(with: settingsData) as? [String: Any],
              let endpointString = settings["blePereodicDataEndpoint"] as? String,
              let endpoint = URL(string: endpointString),
              endpoint.scheme == "https",
              endpoint.host?.hasSuffix("minimed.eu") == true else {
            throw CareLinkAPIError.invalidResponse
        }
        let role = rawRole.uppercased().contains("CARE_PARTNER") ? "carepartner" : "patient"
        let body = ["patientId": patientID, "username": profile.username, "role": role]
        let data = try await request(url: endpoint, method: "POST", body: body)
        let reading: GlucoseReading
        do {
            reading = try CareLinkReadingParser.parse(data, receivedAt: now)
        } catch CareLinkAPIError.invalidResponse {
            throw CareLinkAPIError.invalidReading(CareLinkReadingParser.payloadDiagnostic(data))
        }
        return CareLinkSnapshot(
            reading: reading,
            history: CareLinkReadingParser.history(data, now: now),
            metrics: CareLinkReadingParser.metrics(data),
            availableFieldPaths: CareLinkReadingParser.safeFieldPaths(data)
        )
    }

    static func reauthenticate(token: String) async throws -> String {
        let url = URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("auth_tmp_token=\(token); application_language=es; application_country=es", forHTTPHeaderField: "Cookie")
        request.setValue("https://carelink.minimed.eu/app/home", forHTTPHeaderField: "Referer")
        request.httpBody = Data()

        let (data, response) = try await perform(request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 { throw CareLinkAPIError.authenticationRequired }
        guard (200..<300).contains(http.statusCode) else { throw CareLinkAPIError.http(http.statusCode) }

        if let refreshed = HTTPCookieStorage.shared.cookies(for: url)?
            .first(where: { $0.name == "auth_tmp_token" })?.value,
           refreshed != token,
           !refreshed.isEmpty {
            return refreshed
        }
        let headerFields = http.allHeaderFields.reduce(into: [String: String]()) { fields, item in
            fields[String(describing: item.key)] = String(describing: item.value)
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headerFields, for: url)
        if let refreshed = cookies.first(where: { $0.name == "auth_tmp_token" })?.value,
           !refreshed.isEmpty {
            return refreshed
        }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["auth_tmp_token", "access_token", "token"] {
                if let refreshed = object[key] as? String, !refreshed.isEmpty { return refreshed }
            }
        }
        throw CareLinkAPIError.invalidResponse
    }

    private func identifier(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private func request(path: String) async throws -> Data {
        let url = URL(string: "https://carelink.minimed.eu\(path)")!
        return try await request(url: url, method: "GET", body: Optional<[String: String]>.none)
    }

    private func request<Body: Encodable>(url: URL, method: String, body: Body?) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await Self.perform(request)
        guard let http = response as? HTTPURLResponse else { throw CareLinkAPIError.unavailable }
        if http.statusCode == 401 || http.statusCode == 403 { throw CareLinkAPIError.authenticationRequired }
        guard (200..<300).contains(http.statusCode) else { throw CareLinkAPIError.http(http.statusCode) }
        return data
    }

    private static func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        var lastError: Error?
        for attempt in 0..<3 {
            do {
                return try await URLSession.shared.data(for: request)
            } catch {
                if error is CancellationError { throw error }
                lastError = error
                if attempt < 2 {
                    try await Task.sleep(for: .milliseconds(400 * (attempt + 1)))
                }
            }
        }
        throw lastError ?? CareLinkAPIError.unavailable
    }

    private struct Profile: Decodable { let username: String }
}

enum CareLinkAPIError: Error, Equatable {
    case authenticationRequired, unavailable, invalidResponse
    case invalidReading(String)
    case http(Int)
}

enum CareLinkReadingParser {
    static func parse(_ data: Data, receivedAt: Date) throws -> GlucoseReading {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let glucose = glucoseValue(in: root), glucose > 0,
              let sourceDate = sourceDate(in: root) else { throw CareLinkAPIError.invalidResponse }
        let safeDate = min(sourceDate, receivedAt)
        return try GlucoseReading(
            glucose: glucose,
            unit: unit(in: root),
            trend: trend(in: root),
            sourceTimestamp: safeDate,
            receivedTimestamp: receivedAt,
            status: receivedAt.timeIntervalSince(safeDate) > 600 ? .delayed : .ok
        )
    }

    static func history(_ data: Data, now: Date, limit: Int = 12) -> [GlucoseSample] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let values = root["sgs"] as? [[String: Any]] else { return [] }
        let oldest = now.addingTimeInterval(-60 * 60)
        return values.compactMap { item -> GlucoseSample? in
            guard let value = number(item["sg"]), value > 0,
                  let timestamp = date(item["datetime"]),
                  timestamp >= oldest,
                  timestamp <= now.addingTimeInterval(60) else { return nil }
            return GlucoseSample(timestamp: timestamp, glucose: Int(value.rounded()))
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
        let datedSamples = samples?.filter { date($0["datetime"]) != nil }.count ?? 0
        return [
            "lastSG=\(typeName(root["lastSG"]))",
            "lastSG.sg=\(typeName(last?["sg"]))",
            "sgPositiva=\((number(last?["sg"]) ?? 0) > 0)",
            "lastSG.datetime=\(typeName(last?["datetime"]))",
            "dataLastSG=\(date(last?["datetime"]) != nil)",
            "dataSensor=\(date(root["lastSensorTS"]) != nil)",
            "sgs=\(samples?.count ?? 0)",
            "sgsPositives=\(positiveSamples)",
            "sgsAmbData=\(datedSamples)"
        ].joined(separator: ", ")
    }

    static func safeFieldPaths(_ data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var paths = Set<String>()
        collectFieldPaths(in: root, path: "", depth: 0, into: &paths)
        return paths.sorted()
    }

    static func metrics(_ data: Data) -> CareLinkMetrics {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return CareLinkMetrics(
                activeInsulin: nil, temporaryTargetMinutes: nil, timeInRange: nil,
                averageGlucose: nil, sensorState: nil, sensorBatteryLevel: nil,
                sensorRemainingMinutes: nil, nextCalibrationMinutes: nil, sensorInRange: nil
            )
        }
        let activeInsulin = (root["activeInsulin"] as? [String: Any]).flatMap { number($0["amount"]) }
        let durationHours = number(root["sensorDurationHours"]).map(Int.init) ?? 0
        let durationMinutes = number(root["sensorDurationMinutes"]).map(Int.init) ?? 0
        let rawSensorDuration = durationHours * 60 + durationMinutes
        let sensorDuration = rawSensorDuration > 0 && rawSensorDuration <= 10_080 ? rawSensorDuration : nil
        let rawCalibration = number(root["timeToNextCalibrationMinutes"]).map(Int.init)
        let calibration = rawCalibration.flatMap { $0 >= 0 && $0 <= 1_440 ? $0 : nil }
        let rawBattery = number(root["gstBatteryLevel"])
        let battery = rawBattery.flatMap { $0 >= 0 && $0 <= 100 ? $0 : nil }
        return CareLinkMetrics(
            activeInsulin: activeInsulin,
            temporaryTargetMinutes: temporaryTargetMinutes(in: root),
            timeInRange: number(root["timeInRange"]),
            averageGlucose: number(root["averageSGFloat"]) ?? number(root["averageSG"]),
            sensorState: normalizedSensorState(root["sensorState"] as? String),
            sensorBatteryLevel: battery,
            sensorRemainingMinutes: sensorDuration,
            nextCalibrationMinutes: calibration,
            sensorInRange: bool(root["conduitSensorInRange"])
        )
    }

    private static func normalizedSensorState(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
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

    private static func collectFieldPaths(
        in value: Any,
        path: String,
        depth: Int,
        into paths: inout Set<String>
    ) {
        guard depth < 5 else { return }
        if let dictionary = value as? [String: Any] {
            for key in dictionary.keys.sorted() where !isSensitiveField(key) {
                let childPath = path.isEmpty ? key : "\(path).\(key)"
                paths.insert(childPath)
                if let child = dictionary[key] {
                    collectFieldPaths(in: child, path: childPath, depth: depth + 1, into: &paths)
                }
            }
        } else if let array = value as? [Any] {
            let arrayPath = path + "[]"
            paths.insert(arrayPath)
            for child in array.prefix(3) {
                collectFieldPaths(in: child, path: arrayPath, depth: depth + 1, into: &paths)
            }
        }
    }

    private static func isSensitiveField(_ key: String) -> Bool {
        let normalized = key.lowercased().replacingOccurrences(of: "_", with: "")
        let blocked = [
            "username", "firstname", "lastname", "fullname", "patientname", "devicename",
            "email", "address",
            "phone", "password", "token", "serialnumber", "patientid", "deviceid",
            "accountid", "userid", "profileid", "login"
        ]
        return normalized == "id" || normalized == "name" || blocked.contains { normalized.contains($0) }
    }

    private static func glucoseValue(in root: [String: Any]) -> Int? {
        if let last = root["lastSG"] as? [String: Any],
           let value = number(last["sg"]), value > 0,
           date(last["datetime"]) != nil {
            return Int(value.rounded())
        }
        if let values = root["sgs"] as? [[String: Any]],
           let latest = values.filter({
               (number($0["sg"]) ?? 0) > 0 && date($0["datetime"]) != nil
           }).max(by: {
               date($0["datetime"])! < date($1["datetime"])!
           }),
           let value = number(latest["sg"]) { return Int(value.rounded()) }
        return nil
    }

    private static func sourceDate(in root: [String: Any]) -> Date? {
        if let last = root["lastSG"] as? [String: Any],
           (number(last["sg"]) ?? 0) > 0,
           let value = date(last["datetime"]) {
            return value
        }
        if let values = root["sgs"] as? [[String: Any]],
           let latest = values.filter({ (number($0["sg"]) ?? 0) > 0 })
            .compactMap({ date($0["datetime"]) }).max() {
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

    private static func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }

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

    private static func date(_ value: Any?) -> Date? {
        if let number = number(value) {
            return Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1000 : number)
        }
        guard let string = value as? String else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }
}
