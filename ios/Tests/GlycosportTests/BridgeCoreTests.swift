import XCTest
@testable import Glycosport

final class BridgeCoreTests: XCTestCase {
    private func jwt(expiration: Date) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: ["exp": expiration.timeIntervalSince1970])
        let payload = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "header.\(payload).signature"
    }

    func testCareLinkPatientTokenRecognizesExpiration() throws {
        let expiration = Date(timeIntervalSince1970: 1_900_000_000)
        let token = try jwt(expiration: expiration)

        XCTAssertEqual(CareLinkPatientToken.expiration(token), expiration)
        XCTAssertTrue(CareLinkPatientToken.isValid(token, now: expiration.addingTimeInterval(-60)))
        XCTAssertFalse(CareLinkPatientToken.isValid(token, now: expiration))
        XCTAssertNil(CareLinkPatientToken.expiration("not-a-jwt"))
    }

    func testCareLinkPatientTokenRenewsOnlyInsideSafeMargin() throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        XCTAssertFalse(CareLinkPatientToken.shouldRenew(try jwt(expiration: now.addingTimeInterval(3_601)), now: now))
        XCTAssertTrue(CareLinkPatientToken.shouldRenew(try jwt(expiration: now.addingTimeInterval(3_600)), now: now))
        XCTAssertFalse(CareLinkPatientToken.shouldRenew(try jwt(expiration: now.addingTimeInterval(-1)), now: now))
    }

    func testCareLinkPatientTokenAcceptsOnlyLongerReplacement() throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let current = try jwt(expiration: now.addingTimeInterval(1_800))
        let longer = try jwt(expiration: now.addingTimeInterval(10_800))
        let shorter = try jwt(expiration: now.addingTimeInterval(900))

        XCTAssertTrue(CareLinkPatientToken.isBetterReplacement(longer, than: current, now: now))
        XCTAssertFalse(CareLinkPatientToken.isBetterReplacement(shorter, than: current, now: now))
        XCTAssertFalse(CareLinkPatientToken.isBetterReplacement(current, than: current, now: now))
    }

    func testCareLinkStoredCredentialBuildsHostScopedCookieHeader() throws {
        let token = try jwt(expiration: Date().addingTimeInterval(10_800))
        let credential = CareLinkStoredCredential(token: token, cookies: [
            CareLinkStoredCookie(name: "did", value: "device", domain: "carelink.minimed.eu"),
            CareLinkStoredCookie(name: "login-only", value: "secret", domain: "carelink-login.minimed.eu")
        ])
        let header = credential.cookieHeader(for: URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!)

        XCTAssertTrue(header.contains("did=device"))
        XCTAssertTrue(header.contains("auth_tmp_token=\(token)"))
        XCTAssertFalse(header.contains("login-only"))
    }

    func testCareLinkStoredCredentialMergesRotatedCookies() throws {
        let original = CareLinkStoredCredential(token: "old", cookies: [
            CareLinkStoredCookie(name: "did", value: "device", domain: "carelink.minimed.eu"),
            CareLinkStoredCookie(name: "session", value: "old", domain: "carelink.minimed.eu")
        ])
        let merged = original.merging(token: "new", cookies: [
            CareLinkStoredCookie(name: "session", value: "rotated", domain: "carelink.minimed.eu")
        ])

        XCTAssertEqual(merged.token, "new")
        let header = merged.cookieHeader(for: URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!)
        XCTAssertTrue(header.contains("did=device"))
        XCTAssertTrue(header.contains("session=rotated"))
        XCTAssertFalse(header.contains("session=old"))
    }

    func testCareLinkStoredCookieMigratesCredentialsWithoutHTTPOnlyField() throws {
        let data = Data(#"{"name":"auth0","value":"session","domain":"carelink-login.minimed.eu","path":"/","secure":true}"#.utf8)

        let cookie = try JSONDecoder().decode(CareLinkStoredCookie.self, from: data)

        XCTAssertEqual(cookie.name, "auth0")
        XCTAssertNil(cookie.httpOnly)
        XCTAssertEqual(cookie.httpCookie?.domain, "carelink-login.minimed.eu")
    }

    func testCareLinkReauthenticationPrefersNewestRotatedCookieToken() throws {
        let now = Date()
        let current = try jwt(expiration: now.addingTimeInterval(1_800))
        let rotated = try jwt(expiration: now.addingTimeInterval(10_800))
        let response = try XCTUnwrap(HTTPURLResponse(
            url: URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Authorization": "Bearer \(current)"]
        ))

        let token = CareLinkReauthenticationResponse.token(
            data: Data(),
            response: response,
            additionalCookies: [
                CareLinkStoredCookie(name: "auth_tmp_token", value: current, domain: "carelink.minimed.eu"),
                CareLinkStoredCookie(name: "auth_tmp_token", value: rotated, domain: "carelink.minimed.eu")
            ]
        )

        XCTAssertEqual(token, rotated)
    }

    func testCareLinkReauthenticationExtractsNestedJSONToken() throws {
        let expiration = Date().addingTimeInterval(10_800)
        let expected = try jwt(expiration: expiration)
        let data = try JSONSerialization.data(withJSONObject: ["session": ["access_token": expected]])
        let response = try XCTUnwrap(HTTPURLResponse(
            url: URL(string: "https://carelink.minimed.eu/patient/sso/reauth")!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: nil
        ))

        XCTAssertEqual(CareLinkReauthenticationResponse.token(data: data, response: response), expected)
    }

    func testCareLinkDashboardParserUsesConfiguredOfficialEndpoint() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "retina.endpoints.config": [
                "personal": [
                    "target_url": "https://clcloud.minimed.eu",
                    "dashboard": ["base_uri": "/connect/retina/v1/personalWebView"]
                ]
            ]
        ])

        XCTAssertEqual(
            CareLinkDashboardParser.endpoint(data)?.absoluteString,
            "https://clcloud.minimed.eu/connect/retina/v1/personalWebView"
        )
    }

    func testCareLinkDashboardParserFiltersExactSessionPeriodAndDeduplicatesAggregations() throws {
        let start = Date(timeIntervalSince1970: 1_777_000_000)
        let inRange = start.addingTimeInterval(300)
        let data = try JSONSerialization.data(withJSONObject: [
            "ResponsePayload": [
                "mgdl": [
                    "Agg30d": [[
                        "target": [
                            ["ts": start.addingTimeInterval(-300).timeIntervalSince1970, "sg": 99],
                            ["ts": inRange.timeIntervalSince1970, "sg": 123],
                            ["ts": start.addingTimeInterval(3_900).timeIntervalSince1970, "sg": 140]
                        ]
                    ]],
                    "Agg1d": [[
                        "target": [["ts": inRange.timeIntervalSince1970, "sg": 123]]
                    ]]
                ]
            ]
        ])

        // Same interval selection AppModel applies to the full Dashboard window.
        let end = start.addingTimeInterval(3_600)
        let history = CareLinkDashboardParser.allHistory(data).filter {
            $0.timestamp >= start && $0.timestamp <= end
        }

        XCTAssertEqual(history, [GlucoseSample(timestamp: inRange, glucose: 123)])
        XCTAssertEqual(CareLinkDashboardParser.allHistory(data).count, 3)
    }

    func testCareLinkDashboardParserReadsCurrentSGValueShape() throws {
        let timestamp = Date(timeIntervalSince1970: 1_777_100_000)
        let data = try JSONSerialization.data(withJSONObject: [
            "ResponsePayload": [
                "mgdl": [
                    "Agg1d": [[
                        "from": timestamp.timeIntervalSince1970,
                        "sg": ["sgVal": [
                            ["ts": timestamp.timeIntervalSince1970, "sg": 147]
                        ]]
                    ]]
                ]
            ]
        ])

        XCTAssertEqual(
            CareLinkDashboardParser.allHistory(data),
            [GlucoseSample(timestamp: timestamp, glucose: 147)]
        )
    }

    func testActivityAnalyzerClassifiesStrengthAsResistance() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let samples = (0..<4).map { index in
            activitySample(start: start, minute: index, subSport: 20, zone: 2, glucose: 120 - index)
        }

        let summary = ActivityAnalyzer.summary(for: samples)

        XCTAssertEqual(summary?.classification, .resistance)
        XCTAssertEqual(summary?.initialGlucose, 120)
        XCTAssertEqual(summary?.latestGlucose, 117)
        XCTAssertEqual(summary?.glucoseChange, -3)
    }

    func testActivityAnalyzerPrioritizesProlongedDuration() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let samples = [
            activitySample(start: start, minute: 0, subSport: 19, zone: 2, glucose: 130),
            activitySample(start: start, minute: 95, subSport: 19, zone: 3, glucose: 105)
        ]

        XCTAssertEqual(ActivityAnalyzer.summary(for: samples)?.classification, .prolonged)
    }

    func testActivityAnalyzerUsesHeartRateZonesForAnaerobicEstimate() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let zones = [2, 4, 5, 4, 3]
        let samples = zones.enumerated().map { index, zone in
            activitySample(start: start, minute: index, subSport: 0, zone: zone, glucose: 120)
        }

        XCTAssertEqual(ActivityAnalyzer.summary(for: samples)?.classification, .anaerobic)
    }

    func testActivityAnalyzerFallsBackToGarminAerobicProfileWithoutZones() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let samples = [
            activitySample(start: start, minute: 0, subSport: 0, zone: nil, glucose: 120, sport: 17),
            activitySample(start: start, minute: 46, subSport: 0, zone: nil, glucose: 112, sport: 17)
        ]

        XCTAssertEqual(ActivityAnalyzer.summary(for: samples)?.classification, .aerobic)
    }

    func testActivityAnalyzerReconcilesCareLinkGlucoseAfterTheSession() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let samples = [
            activitySample(start: start, minute: 0, subSport: 0, zone: 2, glucose: nil),
            activitySample(start: start, minute: 30, subSport: 0, zone: 3, glucose: nil)
        ]
        let careLink = [
            StoredGlucoseSample(timestamp: start.addingTimeInterval(5 * 60), glucose: 130),
            StoredGlucoseSample(timestamp: start.addingTimeInterval(25 * 60), glucose: 110)
        ]

        let summary = ActivityAnalyzer.summary(for: samples, glucoseSamples: careLink)

        XCTAssertEqual(summary?.initialGlucose, 130)
        XCTAssertEqual(summary?.latestGlucose, 110)
        XCTAssertEqual(summary?.averageGlucose, 120)
        XCTAssertEqual(summary?.glucoseChange, -20)
    }

    func testActivitySessionGrouperMergesProvisionalGarminStart() throws {
        let explicitStart = Date(timeIntervalSince1970: 1_900_000_000)
        let provisional = activitySample(
            start: explicitStart.addingTimeInterval(-5),
            minute: 0,
            subSport: 0,
            zone: nil,
            glucose: nil,
            hasExplicitStart: false
        )
        let recorded = [
            activitySample(start: explicitStart, minute: 0, subSport: 0, zone: 2, glucose: 125),
            activitySample(start: explicitStart, minute: 1, subSport: 0, zone: 2, glucose: 123)
        ]

        let groups = ActivitySessionGrouper.groups([provisional] + recorded)
        let summary = ActivityAnalyzer.summary(for: try XCTUnwrap(groups.first))

        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.count, 3)
        XCTAssertEqual(summary?.startedAt, explicitStart)
        XCTAssertEqual(summary?.sampleCount, 3)
    }

    func testActivitySessionGrouperKeepsSeparateNearbyActivities() {
        let firstStart = Date(timeIntervalSince1970: 1_900_000_000)
        let secondStart = firstStart.addingTimeInterval(10 * 60)
        let samples = [
            activitySample(start: firstStart, minute: 0, subSport: 0, zone: 2, glucose: 125),
            activitySample(start: secondStart, minute: 0, subSport: 0, zone: 2, glucose: 120)
        ]

        XCTAssertEqual(ActivitySessionGrouper.groups(samples).count, 2)
    }

    func testActivitySessionGrouperMergesFinalSampleWithoutStartAfterPause() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let samples = [
            activitySample(start: start, minute: 0, subSport: 0, zone: 2, glucose: 125),
            activitySample(start: start, minute: 30, subSport: 0, zone: 2, glucose: 115),
            activitySample(
                start: start,
                minute: 45,
                subSport: 0,
                zone: nil,
                glucose: nil,
                hasExplicitStart: false,
                elapsedMinute: 30
            )
        ]

        let groups = ActivitySessionGrouper.groups(samples)

        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.count, 3)
    }

    func testActivitySessionGrouperMergesZeroedStopSampleShownAsDuplicate() throws {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let samples = [
            activitySample(start: start, minute: 0, subSport: 0, zone: 2, glucose: 130),
            activitySample(start: start, minute: 25, subSport: 0, zone: 2, glucose: 115),
            activitySample(
                start: start,
                minute: 25,
                subSport: 0,
                zone: nil,
                glucose: nil,
                hasExplicitStart: false,
                elapsedMinute: 0,
                timerState: 0
            )
        ]

        let groups = ActivitySessionGrouper.groups(samples)
        let summary = ActivityAnalyzer.summary(for: try XCTUnwrap(groups.first))

        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(summary?.durationMinutes, 25)
        XCTAssertEqual(summary?.sampleCount, 3)
        XCTAssertEqual(ActivitySessionGrouper.exportableSamples(in: try XCTUnwrap(groups.first)).count, 2)
    }

    private func activitySample(
        start: Date,
        minute: Int,
        subSport: Int,
        zone: Int?,
        glucose: Int?,
        sport: Int = 1,
        hasExplicitStart: Bool = true,
        elapsedMinute: Int? = nil,
        timerState: Int = 3,
        hrvRMSSD: Double? = nil
    ) -> GarminActivitySample {
        GarminActivitySample(
            timestamp: start.addingTimeInterval(TimeInterval(minute * 60)),
            startTimestamp: hasExplicitStart ? start : nil,
            timerState: timerState, elapsedMilliseconds: (elapsedMinute ?? minute) * 60_000, sport: sport, subSport: subSport,
            heartRate: zone.map { 120 + $0 * 5 }, averageHeartRate: 125, heartRateZone: zone,
            power: nil, averagePower: nil, speed: nil, cadence: nil, distance: nil,
            calories: nil, altitude: 120, totalAscent: 15, temperature: 21.5, latitude: 41.38, longitude: 2.17,
            glucose: glucose, glucoseTimestamp: glucose.map { _ in start.addingTimeInterval(TimeInterval(minute * 60)) },
            temporaryTargetMinutes: nil,
            hrvRMSSD: hrvRMSSD
        )
    }

    func testMockSourceProducesValidReading() async throws {
        let reading = try await MockReadingSource().latestReading()
        XCTAssertEqual(reading.glucose, 112)
        XCTAssertEqual(reading.trend, .downRight)
        XCTAssertEqual(reading.status, .ok)
    }

    func testFreshnessPolicyMarksOldReadingAsStale() {
        let now = Date(timeIntervalSince1970: 10_000)
        let source = now.addingTimeInterval(-901)
        XCTAssertEqual(FreshnessPolicy().classify(sourceTimestamp: source, now: now), .stale)
    }

    @MainActor
    func testStoredGlucoseDeduplicationSurvivesDuplicateTimestamps() {
        let timestamp = Date(timeIntervalSince1970: 1_900_000_000)
        let result = ActivityLog.deduplicatedGlucose([
            StoredGlucoseSample(timestamp: timestamp, glucose: 110),
            StoredGlucoseSample(timestamp: timestamp, glucose: 112)
        ])

        XCTAssertEqual(result, [StoredGlucoseSample(timestamp: timestamp, glucose: 112)])
    }

    @MainActor
    func testStoredGlucoseUsesOneMedianValuePerFiveMinuteInterval() {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let result = ActivityLog.fiveMinuteGlucose([
            StoredGlucoseSample(timestamp: start, glucose: 180),
            StoredGlucoseSample(timestamp: start.addingTimeInterval(20), glucose: 110),
            StoredGlucoseSample(timestamp: start.addingTimeInterval(40), glucose: 120),
            StoredGlucoseSample(timestamp: start.addingTimeInterval(5 * 60), glucose: 125)
        ])

        XCTAssertEqual(result.map(\.glucose), [120, 125])
    }

    func testCareLinkParserKeepsOnlyReadingFields() throws {
        let source = Date(timeIntervalSince1970: 1_800_000_000)
        let payload: [String: Any] = [
            "lastSG": ["sg": 121, "datetime": "2027-01-15T08:00:00Z"],
            "lastSGTrend": "DOWN_SLOW",
            "bgUnits": "MGDL",
            "medicalDeviceSerialNumber": "must-not-be-stored"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let reading = try CareLinkReadingParser.parse(data, receivedAt: source)

        XCTAssertEqual(reading.glucose, 121)
        XCTAssertEqual(reading.trend, .downRight)
        XCTAssertEqual(reading.unit, .mgdl)
    }

    func testCareLinkPayloadDiagnosticReportsShapeWithoutValues() throws {
        let payload: [String: Any] = [
            "lastSG": ["sg": NSNull(), "datetime": "format-no-interpretat"],
            "sgs": [["sg": 121, "datetime": 1_800_000_000]],
            "medicalDeviceSerialNumber": "SECRET"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let diagnostic = CareLinkReadingParser.payloadDiagnostic(data)

        XCTAssertTrue(diagnostic.contains("lastSG.sg=null"))
        XCTAssertTrue(diagnostic.contains("dataLastSG=false"))
        XCTAssertTrue(diagnostic.contains("sgsPositives=1"))
        XCTAssertTrue(diagnostic.contains("sgsAmbData=1"))
        XCTAssertFalse(diagnostic.contains("121"))
        XCTAssertFalse(diagnostic.contains("SECRET"))
    }

    func testCareLinkParserFallsBackToLatestPositiveHistorySample() throws {
        let receivedAt = Date(timeIntervalSince1970: 1_800_000_100)
        let payload: [String: Any] = [
            "lastSG": ["sg": 0],
            "lastSensorTS": 1_800_000_090,
            "sgs": [
                ["sg": 126, "datetime": 1_800_000_000],
                ["sg": 132, "datetime": 1_800_000_060],
                ["sg": 0, "datetime": 1_800_000_090]
            ],
            "lastSGTrend": "FLAT",
            "bgUnits": "MGDL"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let reading = try CareLinkReadingParser.parse(data, receivedAt: receivedAt)

        XCTAssertEqual(reading.glucose, 132)
        XCTAssertEqual(reading.sourceTimestamp, Date(timeIntervalSince1970: 1_800_000_060))
    }

    func testCareLinkHistoryKeepsOneHourSortedAndLimited() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let values: [[String: Any]] = (0..<15).map { index in
            [
                "sg": 100 + index,
                "datetime": Int(now.addingTimeInterval(Double(index - 14) * 300).timeIntervalSince1970)
            ]
        } + [["sg": 60, "datetime": Int(now.addingTimeInterval(-4_000).timeIntervalSince1970)]]
        let data = try JSONSerialization.data(withJSONObject: ["sgs": values])

        let history = CareLinkReadingParser.history(data, now: now, hours: 1, limit: 12)

        XCTAssertEqual(history.count, 12)
        XCTAssertEqual(history.first?.glucose, 103)
        XCTAssertEqual(history.last?.glucose, 114)
        XCTAssertTrue(zip(history, history.dropFirst()).allSatisfy { $0.0.timestamp <= $0.1.timestamp })
    }

    func testCareLinkHistoryKeepsUpToTwentyFourHoursForSessionReconciliation() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let values: [[String: Any]] = [1, 6, 12, 23, 25].map { hoursAgo in
            [
                "sg": 100 + hoursAgo,
                "datetime": Int(now.addingTimeInterval(-Double(hoursAgo) * 3_600).timeIntervalSince1970)
            ]
        }
        let data = try JSONSerialization.data(withJSONObject: ["sgs": values])

        let history = CareLinkReadingParser.history(data, now: now)

        XCTAssertEqual(history.map(\.glucose), [123, 112, 106, 101])
    }

    func testCareLinkHistoryCanRecoverSevenDaysForDelayedSessions() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let values: [[String: Any]] = [1, 24, 72, 144, 192].map { hoursAgo in
            [
                "sg": 100 + hoursAgo,
                "datetime": Int(now.addingTimeInterval(-Double(hoursAgo) * 3_600).timeIntervalSince1970)
            ]
        }
        let data = try JSONSerialization.data(withJSONObject: ["sgs": values])

        let history = CareLinkReadingParser.history(data, now: now, hours: 7 * 24, limit: 7 * 288)

        XCTAssertEqual(history.map(\.glucose), [244, 172, 124, 101])
    }

    func testCareLinkDiagnosticContainsOnlySafeFieldNames() throws {
        let payload: [String: Any] = [
            "activeInsulin": ["amount": 1.25],
            "pumpBatteryLevelPercent": 74,
            "medicalDeviceSerialNumber": "SECRET-SERIAL",
            "patientId": "SECRET-ID",
            "sgs": [["sg": 121, "datetime": 1_800_000_000]]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let paths = CareLinkReadingParser.safeFieldPaths(data)

        XCTAssertTrue(paths.contains("activeInsulin.amount"))
        XCTAssertTrue(paths.contains("pumpBatteryLevelPercent"))
        XCTAssertTrue(paths.contains("sgs[].sg"))
        XCTAssertFalse(paths.joined().contains("SerialNumber"))
        XCTAssertFalse(paths.joined().lowercased().contains("patientid"))
        XCTAssertFalse(paths.joined().contains("SECRET"))
    }

    func testSensorDiagnosticsIncludeOnlyWhitelistedValues() throws {
        let payload: [String: Any] = [
            "sensorState": "NORMAL",
            "gstBatteryLevel": 72,
            "conduitSensorInRange": true,
            "cgmInfo": ["sensorProductModel": "Guardian", "systemId": "SECRET-ID"],
            "medicalDeviceSerialNumber": "SECRET-SERIAL"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let diagnostic = CareLinkReadingParser.sensorDiagnostics(data).joined(separator: "\n")

        XCTAssertTrue(diagnostic.contains("sensorState: NORMAL"))
        XCTAssertTrue(diagnostic.contains("gstBatteryLevel: 72"))
        XCTAssertTrue(diagnostic.contains("conduitSensorInRange: true"))
        XCTAssertTrue(diagnostic.contains("cgmInfo.sensorProductModel: Guardian"))
        XCTAssertFalse(diagnostic.contains("SECRET"))
        XCTAssertFalse(diagnostic.contains("systemId"))
        XCTAssertFalse(diagnostic.contains("SerialNumber"))
    }

    func testCareLinkMetricsExtractPumpAndSensorValues() throws {
        let payload: [String: Any] = [
            "activeInsulin": ["amount": 1.25],
            "timeInRange": 82,
            "aboveHyperLimit": 14,
            "belowHypoLimit": 4,
            "averageSGFloat": 118.4,
            "reservoirRemainingUnits": 96.7,
            "medicalDeviceBatteryLevelPercent": 74,
            "sensorState": "NORMAL",
            "gstBatteryLevel": 75,
            "sensorDurationHours": 5,
            "sensorDurationMinutes": 20,
            "timeToNextCalibrationMinutes": 90,
            "calFreeSensor": false,
            "conduitSensorInRange": true,
            "lastMedicalDeviceDataUpdateServerTime": "2027-01-15T08:00:00Z",
            "lastConduitUpdateServerTime": "2027-01-15T07:59:00Z",
            "pumpCommunicationState": "CONNECTED",
            "conduitInRange": true,
            "conduitMedicalDeviceInRange": false
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let metrics = CareLinkReadingParser.metrics(data)

        XCTAssertEqual(metrics.activeInsulin, 1.25)
        XCTAssertEqual(metrics.timeInRange, 82)
        XCTAssertEqual(metrics.aboveRange, 14)
        XCTAssertEqual(metrics.belowRange, 4)
        XCTAssertEqual(metrics.averageGlucose, 118.4)
        XCTAssertEqual(metrics.reservoirUnits, 96.7)
        XCTAssertEqual(metrics.pumpBatteryLevel, 74)
        XCTAssertEqual(metrics.sensorState, "NORMAL")
        XCTAssertEqual(metrics.sensorBatteryLevel, 75)
        XCTAssertEqual(metrics.sensorRemainingMinutes, 320)
        XCTAssertEqual(metrics.nextCalibrationMinutes, 90)
        XCTAssertEqual(metrics.sensorCalibrationFree, false)
        XCTAssertEqual(metrics.sensorInRange, true)
        XCTAssertEqual(metrics.lastMedicalDeviceUpdate, ISO8601DateFormatter().date(from: "2027-01-15T08:00:00Z"))
        XCTAssertEqual(metrics.lastConduitUpdate, ISO8601DateFormatter().date(from: "2027-01-15T07:59:00Z"))
        XCTAssertEqual(metrics.pumpCommunicationState, "CONNECTED")
        XCTAssertEqual(metrics.conduitInRange, true)
        XCTAssertEqual(metrics.medicalDeviceInRange, false)
        XCTAssertNil(metrics.temporaryTargetMinutes)
    }

    func testCareLinkSensorSentinelsAndEquivalentDurations() throws {
        let payload: [String: Any] = [
            "sensorState": "NO_ERROR_MESSAGE",
            "gstBatteryLevel": 255,
            "sensorDurationHours": 138,
            "sensorDurationMinutes": 8_298,
            "timeToNextCalibrationMinutes": 65_535,
            "calFreeSensor": true,
            "conduitSensorInRange": true
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let metrics = CareLinkReadingParser.metrics(data)

        XCTAssertEqual(metrics.sensorState, "OK")
        XCTAssertNil(metrics.sensorBatteryLevel)
        XCTAssertEqual(metrics.sensorRemainingMinutes, 8_298)
        XCTAssertNil(metrics.nextCalibrationMinutes)
        XCTAssertEqual(metrics.sensorCalibrationFree, true)
        XCTAssertEqual(metrics.sensorInRange, true)
    }

    func testCareLinkMetricsAcceptSensorValuesEncodedAsText() throws {
        let payload: [String: Any] = [
            "sensorState": "NORMAL",
            "gstBatteryLevel": "68",
            "sensorDurationHours": "4",
            "sensorDurationMinutes": "15",
            "timeToNextCalibHours": "2",
            "conduitSensorInRange": "true"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let metrics = CareLinkReadingParser.metrics(data)

        XCTAssertEqual(metrics.sensorState, "NORMAL")
        XCTAssertEqual(metrics.sensorBatteryLevel, 68)
        XCTAssertEqual(metrics.sensorRemainingMinutes, 255)
        XCTAssertEqual(metrics.nextCalibrationMinutes, 120)
        XCTAssertEqual(metrics.sensorInRange, true)
    }

    func testCareLinkSavedLoginRoundTripsAsOneAtomicPayload() throws {
        let original = CareLinkSavedLogin(
            username: "user+carelink@example.test",
            password: "a complex 🔐 password"
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(CareLinkSavedLogin.self, from: data)

        XCTAssertEqual(decoded, original)
    }

    func testActivityExportIncludesBackfilledGlucoseSeries() throws {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let activity = activitySample(start: start, minute: 0, subSport: 0, zone: 2, glucose: nil)
        let glucose = StoredGlucoseSample(timestamp: start, glucose: 123)
        let session = ExportedActivitySession(
            name: "Volta de prova",
            startedAt: start,
            endedAt: start.addingTimeInterval(30 * 60),
            durationMinutes: 30
        )
        let export = ActivityExport(
            version: 3,
            activitySamples: [activity],
            glucoseSamples: [glucose],
            sessions: [session]
        )

        let data = try JSONEncoder().encode(export)
        let decoded = try JSONDecoder().decode(ActivityExport.self, from: data)

        XCTAssertEqual(decoded.activitySamples, [activity])
        XCTAssertEqual(decoded.glucoseSamples, [glucose])
        XCTAssertEqual(decoded.sessions, [session])
        XCTAssertTrue(decoded.interventions.isEmpty)
    }

    func testActivityExportIncludesCarbohydrateAndInsulinInterventions() throws {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let interventions = [
            SessionIntervention(
                sessionStart: start,
                timestamp: start.addingTimeInterval(10 * 60),
                kind: .carbohydrates,
                amount: 20
            ),
            SessionIntervention(
                sessionStart: start,
                timestamp: start.addingTimeInterval(25 * 60),
                kind: .insulin,
                amount: 1.5
            )
        ]
        let export = ActivityExport(
            version: 5,
            activitySamples: [],
            glucoseSamples: [],
            sessions: [],
            interventions: interventions
        )

        let data = try JSONEncoder().encode(export)
        let decoded = try JSONDecoder().decode(ActivityExport.self, from: data)

        XCTAssertEqual(decoded.interventions, interventions)
        XCTAssertEqual(decoded.interventions.map(\.kind), [.carbohydrates, .insulin])
        XCTAssertEqual(decoded.interventions.map(\.amount), [20, 1.5])
    }

    func testInterventionAnalyzerCalculatesGlucoseChangesAt15_30And60Minutes() throws {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let intervention = SessionIntervention(
            sessionStart: start,
            timestamp: start.addingTimeInterval(10 * 60),
            kind: .carbohydrates,
            amount: 15
        )
        let glucose = [
            StoredGlucoseSample(timestamp: start.addingTimeInterval(5 * 60), glucose: 100),
            StoredGlucoseSample(timestamp: start.addingTimeInterval(25 * 60), glucose: 112),
            StoredGlucoseSample(timestamp: start.addingTimeInterval(40 * 60), glucose: 125),
            StoredGlucoseSample(timestamp: start.addingTimeInterval(70 * 60), glucose: 118)
        ]

        let response = try XCTUnwrap(InterventionAnalyzer.glucoseResponse(to: intervention, glucose: glucose))

        XCTAssertEqual(response.baseline, 100)
        XCTAssertEqual(response.change(after: 15), 12)
        XCTAssertEqual(response.change(after: 30), 25)
        XCTAssertEqual(response.change(after: 60), 18)
    }

    func testSessionHRVCalculatorBuildsNightStartEndAndAverage() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2030, month: 1, day: 2, hour: 10
        )))
        let end = start.addingTimeInterval(60 * 60)
        let values: [(date: Date, milliseconds: Double)] = [
            (start.addingTimeInterval(-10 * 60 * 60), 40),
            (start.addingTimeInterval(-5 * 60), 50),
            (start.addingTimeInterval(20 * 60), 60),
            (end.addingTimeInterval(-5 * 60), 70)
        ]

        let result = SessionHRVCalculator.values(
            samples: values,
            start: start,
            end: end,
            calendar: calendar
        )

        XCTAssertEqual(result.previousNight, 45)
        XCTAssertEqual(result.initial, 50)
        XCTAssertEqual(result.final, 70)
        XCTAssertEqual(result.average, 65)
    }

    func testActivityAnalyzerSummarizesGarminRMSSD() throws {
        let start = Date(timeIntervalSince1970: 1_900_000_000)
        let samples = [
            activitySample(start: start, minute: 0, subSport: 0, zone: 2, glucose: 120, hrvRMSSD: 42),
            activitySample(start: start, minute: 1, subSport: 0, zone: 2, glucose: 118, hrvRMSSD: 48),
            activitySample(start: start, minute: 2, subSport: 0, zone: 2, glucose: 116, hrvRMSSD: 54)
        ]

        let summary = try XCTUnwrap(ActivityAnalyzer.summary(for: samples))

        XCTAssertEqual(summary.initialHRV, 42)
        XCTAssertEqual(summary.finalHRV, 54)
        XCTAssertEqual(summary.averageHRV, 48)
    }

    func testPreviousSessionExportWithoutHRVRemainsDecodable() throws {
        let json = """
        {
          "name": "Sessió antiga",
          "startedAt": 1900000000,
          "endedAt": 1900003600,
          "durationMinutes": 60
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        let session = try decoder.decode(ExportedActivitySession.self, from: Data(json.utf8))

        XCTAssertNil(session.previousNightHRV)
        XCTAssertNil(session.initialHRV)
        XCTAssertNil(session.finalHRV)
        XCTAssertNil(session.averageHRV)
    }
}
