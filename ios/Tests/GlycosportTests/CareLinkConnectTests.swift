import XCTest
@testable import Glycosport

final class CareLinkConnectTests: XCTestCase {
    // Shapes match Medtronic's public discovery and SSO documents; values are fictitious.
    private let discovery = """
    {"supportedCountries":[{"US":{"region":"US"}},{"ES":{"region":"EU"}}],
     "CP":[{"region":"US","UseSSOConfiguration":"Auth0SSOConfiguration",
            "Auth0SSOConfiguration":"https://carelink.minimed.com/configs/us.json",
            "baseUrlCareLink":"https://carelink.minimed.com/api/carepartner/v2",
            "baseUrlCumulus":"https://clcloud.minimed.com/connect/carepartner/v13"},
           {"region":"EU","UseSSOConfiguration":"Auth0SSOConfiguration",
            "Auth0SSOConfiguration":"https://carelink.minimed.eu/configs/eu.json",
            "baseUrlCareLink":"https://carelink.minimed.eu/api/carepartner/v2",
            "baseUrlCumulus":"https://clcloud.minimed.eu/connect/carepartner/v13"}]}
    """
    private let sso = """
    {"server":{"hostname":"carelink-login.minimed.eu","port":443,"prefix":""},
     "client":{"client_id":"test-client","client_secret":"","scope":"profile openid offline_access",
               "redirect_uri":"com.medtronic.carepartner:/sso","audience":"test.audience"},
     "system_endpoints":{"authorization_endpoint_path":"/authorize","token_endpoint_path":"/oauth/token"}}
    """

    private func configuration() throws -> CareLinkConnectConfiguration {
        let region = try CareLinkConnectConfiguration.regionConfiguration(discovery: Data(discovery.utf8), country: "es")
        return try CareLinkConnectConfiguration.make(region: region, sso: Data(sso.utf8))
    }

    private func jwt(_ payload: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return "header.\(CareLinkPKCE.base64URL(data)).signature"
    }

    func testConfigurationSelectsCountryRegionAndBuildsEndpoints() throws {
        let configuration = try configuration()

        XCTAssertEqual(configuration.region, "EU")
        XCTAssertEqual(configuration.authorizeURL.absoluteString, "https://carelink-login.minimed.eu/authorize")
        XCTAssertEqual(configuration.tokenURL.absoluteString, "https://carelink-login.minimed.eu/oauth/token")
        XCTAssertEqual(configuration.baseURLCumulus.host, "clcloud.minimed.eu")
        XCTAssertEqual(configuration.clientID, "test-client")
        XCTAssertEqual(configuration.audience, "test.audience")
    }

    func testConfigurationRejectsEndpointsOutsideMiniMedDomains() throws {
        let tampered = discovery.replacingOccurrences(
            of: "https://clcloud.minimed.eu/connect/carepartner/v13",
            with: "https://minimed.eu.attacker.example/connect"
        )
        XCTAssertThrowsError(try CareLinkConnectConfiguration.regionConfiguration(discovery: Data(tampered.utf8), country: "ES"))
        XCTAssertNil(CareLinkConnectConfiguration.trustedURL("http://carelink.minimed.eu/x"))
        XCTAssertNotNil(CareLinkConnectConfiguration.trustedURL("https://carelink.minimed.eu/x"))
    }

    /// The saved CareLink login is typed only into Medtronic pages, never into a page a link led to.
    func testSavedLoginIsOnlyFilledOnMedtronicHosts() {
        XCTAssertTrue(CareLinkBrowserModel.isCareLinkHost(URL(string: "https://carelink.minimed.eu/app/login")))
        XCTAssertTrue(CareLinkBrowserModel.isCareLinkHost(URL(string: "https://carelink-login.minimed.eu/u/login")))
        XCTAssertTrue(CareLinkBrowserModel.isCareLinkHost(URL(string: "https://mdtlogin.medtronic.com/")))
        XCTAssertFalse(CareLinkBrowserModel.isCareLinkHost(URL(string: "https://example.com/login")))
        XCTAssertFalse(CareLinkBrowserModel.isCareLinkHost(URL(string: "https://minimed.eu.example.com/")))
        XCTAssertFalse(CareLinkBrowserModel.isCareLinkHost(URL(string: "https://evilminimed.eu/")))
        XCTAssertFalse(CareLinkBrowserModel.isCareLinkHost(URL(string: "http://carelink.minimed.eu/")))
        XCTAssertFalse(CareLinkBrowserModel.isCareLinkHost(nil))
    }

    func testPKCEChallengeIsBase64URLSHA256OfVerifier() {
        let pkce = CareLinkPKCE(verifier: "dBjftJeZ4CVP-mJ92K9KmP2dBEo1-qkK7Mv3jhh4gnY", state: "s")
        XCTAssertEqual(pkce.challenge, "mY_tL67awY19gdAnyF0rwssQPCY_lbfWQdiFYLLbcFM")
        XCTAssertNotEqual(CareLinkPKCE().verifier, CareLinkPKCE().verifier)
    }

    func testAuthorizationURLCarriesPKCEStateAndAudience() throws {
        let pkce = CareLinkPKCE(verifier: "verifier", state: "state-1")
        let url = try configuration().authorizationURL(pkce: pkce)
        let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name, $0.value ?? "") })

        XCTAssertEqual(items["code_challenge"], pkce.challenge)
        XCTAssertEqual(items["code_challenge_method"], "S256")
        XCTAssertEqual(items["state"], "state-1")
        XCTAssertEqual(items["audience"], "test.audience")
        XCTAssertEqual(items["redirect_uri"], "com.medtronic.carepartner:/sso")
        XCTAssertTrue(items["scope"]?.contains("offline_access") == true)
    }

    func testRedirectReturnsCodeOnlyForMatchingState() throws {
        let configuration = try configuration()
        let redirect = URL(string: "com.medtronic.carepartner:/sso?code=abc&state=state-1")!

        XCTAssertEqual(try configuration.authorizationCode(from: redirect, expectedState: "state-1"), "abc")
        XCTAssertThrowsError(try configuration.authorizationCode(from: redirect, expectedState: "other"))
        XCTAssertNil(try configuration.authorizationCode(
            from: URL(string: "https://carelink-login.minimed.eu/u/login")!, expectedState: "state-1"
        ))
        XCTAssertThrowsError(try configuration.authorizationCode(
            from: URL(string: "com.medtronic.carepartner:/sso?error=access_denied&state=state-1")!,
            expectedState: "state-1"
        ))
    }

    func testRefreshKeepsPreviousRefreshTokenWhenNotRotated() throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let access = try jwt(["exp": now.addingTimeInterval(3_600).timeIntervalSince1970])
        let response = try JSONSerialization.data(withJSONObject: ["access_token": access, "expires_in": 3_600])
        let credential = try CareLinkConnectCredential.from(
            tokenResponse: response, configuration: try configuration(), previousRefreshToken: "old-refresh", now: now
        )

        XCTAssertEqual(credential.refreshToken, "old-refresh")
        XCTAssertEqual(credential.expiresAt, now.addingTimeInterval(3_600))
        XCTAssertFalse(credential.needsRefresh(now: now))
        XCTAssertTrue(credential.needsRefresh(now: now.addingTimeInterval(3_600 - 599)))
    }

    func testRotatedRefreshTokenReplacesPreviousOne() throws {
        let response = try JSONSerialization.data(withJSONObject: [
            "access_token": "opaque", "refresh_token": "new-refresh", "expires_in": 60
        ])
        let credential = try CareLinkConnectCredential.from(
            tokenResponse: response, configuration: try configuration(), previousRefreshToken: "old-refresh"
        )
        XCTAssertEqual(credential.refreshToken, "new-refresh")
    }

    func testTokenEndpointInvalidGrantIsRecognized() throws {
        XCTAssertTrue(CareLinkConnectHTTP.isInvalidGrant(Data(#"{"error":"invalid_grant"}"#.utf8)))
        XCTAssertFalse(CareLinkConnectHTTP.isInvalidGrant(Data(#"{"error":"temporarily_unavailable"}"#.utf8)))
    }

    func testOnlyAnInvalidGrantFromTheTokenEndpointEndsTheSession() {
        let revoked = Data(#"{"error":"invalid_grant"}"#.utf8), page = Data("<html>Access denied</html>".utf8)
        XCTAssertTrue(CareLinkConnectHTTP.expiresSession(status: 400, body: revoked, isTokenEndpoint: true))
        XCTAssertTrue(CareLinkConnectHTTP.expiresSession(status: 401, body: revoked, isTokenEndpoint: true))
        XCTAssertFalse(CareLinkConnectHTTP.expiresSession(status: 403, body: page, isTokenEndpoint: true))   // a CDN or firewall page
        XCTAssertFalse(CareLinkConnectHTTP.expiresSession(status: 401, body: Data(), isTokenEndpoint: true))
        XCTAssertTrue(CareLinkConnectHTTP.expiresSession(status: 401, body: Data(), isTokenEndpoint: false))
        XCTAssertFalse(CareLinkConnectHTTP.expiresSession(status: 500, body: Data(), isTokenEndpoint: false))
    }

    func testUsernameComesFromTokenDetails() throws {
        let token = try jwt(["token_details": ["preferred_username": "test-user"]])
        XCTAssertEqual(CareLinkConnectToken.username(token), "test-user")
        XCTAssertNil(CareLinkConnectToken.username("opaque"))
    }

    func testPatientDataWrapperIsUnwrappedForTheSharedParser() throws {
        let wrapped = try JSONSerialization.data(withJSONObject: [
            "patientData": ["lastSG": ["sg": 118, "datetime": "2030-01-01T10:00:00Z"], "lastSGTrend": "UP"]
        ])
        let now = ISO8601DateFormatter().date(from: "2030-01-01T10:03:00Z")!
        let snapshot = try CareLinkAPI.snapshot(from: CareLinkConnectPayload.unwrapped(wrapped), now: now)

        XCTAssertEqual(snapshot.reading.glucose, 118)
        XCTAssertEqual(snapshot.reading.trend, .up)
    }
}

final class CareLinkConnectPayloadTests: XCTestCase {
    /// Shape reported by a real CareLink Connect response: readings carry
    /// `timestamp` instead of `datetime`.
    func testConnectReadingsWithTimestampKeyAreParsed() throws {
        let madrid = TimeZone(identifier: "Europe/Madrid")!
        let utc = ISO8601DateFormatter()
        let data = try JSONSerialization.data(withJSONObject: [
            "lastSG": ["sg": 131, "timestamp": "2026-07-01T16:30:00.000Z", "sensorState": "NO_ERROR_MESSAGE"],
            "sgs": [
                ["sg": 128, "timestamp": "2026-07-01T16:25:00.000Z"],
                ["sg": 131, "timestamp": "2026-07-01T16:30:00.000Z"]
            ],
            "lastSGTrend": "UP"
        ])
        let now = utc.date(from: "2026-07-01T14:31:00Z")!
        let snapshot = try CareLinkReadingParser.$pumpTimeZone.withValue(madrid) {
            try CareLinkAPI.snapshot(from: data, now: now)
        }

        XCTAssertEqual(snapshot.reading.glucose, 131)
        XCTAssertEqual(snapshot.reading.sourceTimestamp, utc.date(from: "2026-07-01T14:30:00Z"))
        XCTAssertEqual(snapshot.history.count, 2)
    }

    func testDiagnosticListsFieldNamesOnly() throws {
        let data = try JSONSerialization.data(withJSONObject: ["lastSG": ["sg": 0, "stamp": "x"]])
        let diagnostic = CareLinkReadingParser.payloadDiagnostic(data)
        XCTAssertTrue(diagnostic.contains("lastSG.camps=sg|stamp"))
    }
}
