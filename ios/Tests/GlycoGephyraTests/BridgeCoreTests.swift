import XCTest
@testable import GlycoGephyra

final class BridgeCoreTests: XCTestCase {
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

    func testCareLinkParserAcceptsNumericStrings() throws {
        let receivedAt = Date(timeIntervalSince1970: 1_800_000_100)
        let payload: [String: Any] = [
            "lastSG": ["sg": "137", "datetime": "1800000000000"],
            "lastSGTrend": "FLAT",
            "bgUnits": "MGDL"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let reading = try CareLinkReadingParser.parse(data, receivedAt: receivedAt)

        XCTAssertEqual(reading.glucose, 137)
        XCTAssertEqual(reading.sourceTimestamp, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(reading.trend, .flat)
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

        let history = CareLinkReadingParser.history(data, now: now)

        XCTAssertEqual(history.count, 12)
        XCTAssertEqual(history.first?.glucose, 103)
        XCTAssertEqual(history.last?.glucose, 114)
        XCTAssertTrue(zip(history, history.dropFirst()).allSatisfy { $0.0.timestamp <= $0.1.timestamp })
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

    func testCareLinkMetricsExtractPumpAndSensorValues() throws {
        let payload: [String: Any] = [
            "activeInsulin": ["amount": 1.25],
            "timeInRange": 82,
            "averageSGFloat": 118.4,
            "sensorState": "NORMAL",
            "gstBatteryLevel": 75,
            "sensorDurationHours": 5,
            "sensorDurationMinutes": 20,
            "timeToNextCalibrationMinutes": 90,
            "conduitSensorInRange": true
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)

        let metrics = CareLinkReadingParser.metrics(data)

        XCTAssertEqual(metrics.activeInsulin, 1.25)
        XCTAssertEqual(metrics.timeInRange, 82)
        XCTAssertEqual(metrics.averageGlucose, 118.4)
        XCTAssertEqual(metrics.sensorState, "NORMAL")
        XCTAssertEqual(metrics.sensorBatteryLevel, 75)
        XCTAssertEqual(metrics.sensorRemainingMinutes, 320)
        XCTAssertEqual(metrics.nextCalibrationMinutes, 90)
        XCTAssertEqual(metrics.sensorInRange, true)
        XCTAssertNil(metrics.temporaryTargetMinutes)
    }

    func testCareLinkCredentialBuildsPersistentCookieHeader() {
        let credential = CareLinkCredential(
            token: "new-token",
            cookies: [
                CareLinkCookie(name: "session", value: "persistent", domain: ".minimed.eu"),
                CareLinkCookie(
                    name: "expired",
                    value: "discarded",
                    domain: ".minimed.eu",
                    expiresAt: Date(timeIntervalSinceNow: -60)
                )
            ]
        )

        let header = credential.cookieHeader(for: URL(string: "https://carelink.minimed.eu/patient/users/me")!)
        XCTAssertTrue(header.contains("auth_tmp_token=new-token"))
        XCTAssertTrue(header.contains("session=persistent"))
        XCTAssertFalse(header.contains("expired=discarded"))
        XCTAssertTrue(header.contains("application_country=es"))
    }

    func testCareLinkCredentialScopesCookiesToTheirDomains() {
        let credential = CareLinkCredential(
            token: "token",
            cookies: [
                CareLinkCookie(name: "auth0", value: "login-session", domain: "carelink-login.minimed.eu"),
                CareLinkCookie(name: "application_country", value: "es", domain: "carelink.minimed.eu")
            ]
        )

        let apiHeader = credential.cookieHeader(for: URL(string: "https://carelink.minimed.eu/patient/users/me")!)
        let loginHeader = credential.cookieHeader(for: URL(string: "https://carelink-login.minimed.eu/authorize")!)

        XCTAssertFalse(apiHeader.contains("auth0="))
        XCTAssertTrue(apiHeader.contains("auth_tmp_token=token"))
        XCTAssertTrue(loginHeader.contains("auth0=login-session"))
        XCTAssertFalse(loginHeader.contains("auth_tmp_token="))
    }

    func testCareLinkCredentialMergesRotatedTokenAndCookies() {
        let original = CareLinkCredential(
            token: "old-token",
            cookies: [CareLinkCookie(name: "session", value: "old", domain: ".minimed.eu")]
        )
        let refreshed = original.merging(
            token: "new-token",
            cookies: [CareLinkCookie(name: "session", value: "new", domain: ".minimed.eu")]
        )

        XCTAssertEqual(refreshed.token, "new-token")
        let header = refreshed.cookieHeader(for: URL(string: "https://carelink.minimed.eu")!)
        XCTAssertTrue(header.contains("session=new"))
        XCTAssertFalse(header.contains("session=old"))
    }

    func testCareLinkDiagnosticReportNeverContainsSecrets() {
        let secretCookie = CareLinkCookie(
            name: "session_cookie",
            value: "DO-NOT-REPORT-COOKIE-VALUE",
            domain: ".minimed.eu"
        )
        let diagnostics = CareLinkDiagnostics(
            tokenExpiresAt: Date(timeIntervalSince1970: 1_800_000_000),
            cookies: [CareLinkCookieMetadata(secretCookie)],
            events: [
                CareLinkDiagnosticEvent(
                    date: Date(timeIntervalSince1970: 1_799_999_000),
                    operation: "refresh",
                    result: "http_200",
                    detail: "token_rotated"
                )
            ]
        )

        XCTAssertTrue(diagnostics.report.contains("session_cookie"))
        XCTAssertTrue(diagnostics.report.contains(".minimed.eu"))
        XCTAssertTrue(diagnostics.report.contains("http_200"))
        XCTAssertFalse(diagnostics.report.contains("DO-NOT-REPORT-COOKIE-VALUE"))
    }
}
