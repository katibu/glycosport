import CryptoKit
import Foundation
import Security

// CareLink Connect: the OAuth 2.0 (Auth0) flow used by Medtronic's CareLink
// Connect app. Unlike the patient web session it issues a refresh token, so
// the connection can be renewed without a browser, also in the background.
// Endpoints and the public client are read at runtime from Medtronic's public
// discovery document; nothing secret is embedded here.

enum CareLinkConnectDiscovery {
    static let url = URL(string: "https://clcloud.minimed.eu/connect/carepartner/v13/discover/android/3.6")!
    static let country = "ES"
}

struct CareLinkConnectConfiguration: Codable, Equatable, Sendable {
    let region: String
    let baseURLCareLink: URL
    let baseURLCumulus: URL
    let authorizeURL: URL
    let tokenURL: URL
    let clientID: String
    let scope: String
    let redirectURI: String
    let audience: String?

    static func resolve(country: String = CareLinkConnectDiscovery.country) async throws -> Self {
        let discovery = try await CareLinkConnectHTTP.get(CareLinkConnectDiscovery.url)
        let region = try regionConfiguration(discovery: discovery, country: country)
        let sso = try await CareLinkConnectHTTP.get(region.ssoURL)
        return try make(region: region, sso: sso)
    }

    struct Region: Equatable, Sendable {
        let name: String
        let baseURLCareLink: URL
        let baseURLCumulus: URL
        let ssoURL: URL
    }

    static func regionConfiguration(discovery: Data, country: String) throws -> Region {
        guard let root = try JSONSerialization.jsonObject(with: discovery) as? [String: Any],
              let countries = root["supportedCountries"] as? [[String: Any]],
              let regionName = countries
                .compactMap({ ($0[country.uppercased()] as? [String: Any])?["region"] as? String })
                .first,
              let regions = root["CP"] as? [[String: Any]],
              let region = regions.first(where: { ($0["region"] as? String) == regionName }),
              let ssoKey = region["UseSSOConfiguration"] as? String,
              let ssoURL = trustedURL(region[ssoKey]),
              let careLink = trustedURL(region["baseUrlCareLink"]),
              let cumulus = trustedURL(region["baseUrlCumulus"]) else {
            throw GlucoseSourceError.invalidResponse
        }
        return Region(name: regionName, baseURLCareLink: careLink, baseURLCumulus: cumulus, ssoURL: ssoURL)
    }

    static func make(region: Region, sso: Data) throws -> Self {
        guard let root = try JSONSerialization.jsonObject(with: sso) as? [String: Any],
              let server = root["server"] as? [String: Any],
              let hostname = server["hostname"] as? String,
              let client = root["client"] as? [String: Any],
              let clientID = client["client_id"] as? String, !clientID.isEmpty,
              let scope = client["scope"] as? String,
              let redirectURI = client["redirect_uri"] as? String,
              let endpoints = root["system_endpoints"] as? [String: Any],
              let authorizePath = endpoints["authorization_endpoint_path"] as? String,
              let tokenPath = endpoints["token_endpoint_path"] as? String else {
            throw GlucoseSourceError.invalidResponse
        }
        var base = URLComponents()
        base.scheme = "https"
        base.host = hostname
        if let port = (server["port"] as? NSNumber)?.intValue, port != 443 { base.port = port }
        let prefix = ((server["prefix"] as? String) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        func endpoint(_ path: String) -> URL? {
            var components = base
            components.path = "/" + [prefix, path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))]
                .filter { !$0.isEmpty }.joined(separator: "/")
            return trustedURL(components.url?.absoluteString)
        }
        guard let authorizeURL = endpoint(authorizePath), let tokenURL = endpoint(tokenPath) else {
            throw GlucoseSourceError.invalidResponse
        }
        return CareLinkConnectConfiguration(
            region: region.name,
            baseURLCareLink: region.baseURLCareLink,
            baseURLCumulus: region.baseURLCumulus,
            authorizeURL: authorizeURL,
            tokenURL: tokenURL,
            clientID: clientID,
            scope: scope,
            redirectURI: redirectURI,
            audience: client["audience"] as? String
        )
    }

    /// Only HTTPS endpoints on Medtronic's own MiniMed domains are accepted, so
    /// a tampered discovery document cannot redirect tokens elsewhere.
    static func trustedURL(_ value: Any?) -> URL? {
        guard let string = value as? String,
              let url = URL(string: string),
              url.scheme == "https",
              let host = url.host?.lowercased(),
              ["minimed.eu", "minimed.com"].contains(where: { host == $0 || host.hasSuffix(".\($0)") }) else {
            return nil
        }
        return url
    }

    func authorizationURL(pkce: CareLinkPKCE) -> URL {
        var components = URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: pkce.state)
        ]
        if let audience { items.append(URLQueryItem(name: "audience", value: audience)) }
        components.queryItems = items
        return components.url!
    }

    /// Returns the authorization code when `url` is the OAuth redirect for this
    /// login attempt. A redirect with a different state is rejected.
    func authorizationCode(from url: URL, expectedState: String) throws -> String? {
        guard let redirect = URL(string: redirectURI),
              url.scheme?.lowercased() == redirect.scheme?.lowercased() else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if items.contains(where: { $0.name == "error" }) { throw GlucoseSourceError.authenticationRequired }
        guard items.first(where: { $0.name == "state" })?.value == expectedState,
              let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            throw GlucoseSourceError.authenticationRequired
        }
        return code
    }
}

struct CareLinkPKCE: Equatable, Sendable {
    let verifier: String
    let challenge: String
    let state: String

    init() {
        self.init(verifier: Self.randomToken(bytes: 48), state: Self.randomToken(bytes: 24))
    }

    init(verifier: String, state: String) {
        self.verifier = verifier
        self.state = state
        challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private static func randomToken(bytes count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return base64URL(Data(bytes))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

struct CareLinkConnectCredential: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var configuration: CareLinkConnectConfiguration

    /// Renew ten minutes before expiry so a background wake-up never starts
    /// with a token that expires mid-request.
    func needsRefresh(now: Date = Date()) -> Bool {
        expiresAt.timeIntervalSince(now) < 10 * 60
    }

    /// Applies a token endpoint response. Auth0 may rotate the refresh token;
    /// when it does not return one, the current refresh token stays valid.
    static func from(
        tokenResponse data: Data,
        configuration: CareLinkConnectConfiguration,
        previousRefreshToken: String? = nil,
        now: Date = Date()
    ) throws -> Self {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessToken = root["access_token"] as? String, !accessToken.isEmpty,
              let refreshToken = (root["refresh_token"] as? String) ?? previousRefreshToken,
              !refreshToken.isEmpty else {
            throw GlucoseSourceError.invalidResponse
        }
        let expiresIn = (root["expires_in"] as? NSNumber)?.doubleValue
        let expiresAt = CareLinkPatientToken.expiration(accessToken)
            ?? expiresIn.map { now.addingTimeInterval($0) }
            ?? now.addingTimeInterval(60 * 60)
        return CareLinkConnectCredential(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt,
            configuration: configuration
        )
    }
}

enum CareLinkConnectToken {
    /// CareLink puts the login name in the access token (`token_details`).
    static func username(_ accessToken: String) -> String? {
        let parts = accessToken.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var encoded = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        encoded.append(String(repeating: "=", count: (4 - encoded.count % 4) % 4))
        guard let data = Data(base64Encoded: encoded),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let details = payload["token_details"] as? [String: Any]
        return (details?["preferred_username"] as? String) ?? (payload["preferred_username"] as? String)
    }
}

/// Single owner of the CareLink Connect credential. Refreshes are serialized:
/// Auth0 rotates refresh tokens, and two parallel refreshes with the same token
/// would make the second one fail and wrongly end the session.
actor CareLinkConnectClient {
    private struct Profile: Sendable {
        let username: String
        let role: String
        let patientID: String?
    }

    private let store = CareLinkConnectCredentialStore()
    private var profile: Profile?
    private var refreshTask: Task<CareLinkConnectCredential, Error>?

    nonisolated var hasCredential: Bool { CareLinkConnectCredentialStore().read() != nil }

    func signIn(code: String, pkce: CareLinkPKCE, configuration: CareLinkConnectConfiguration) async throws {
        let data = try await CareLinkConnectHTTP.postForm(configuration.tokenURL, fields: [
            "grant_type": "authorization_code",
            "client_id": configuration.clientID,
            "code": code,
            "redirect_uri": configuration.redirectURI,
            "code_verifier": pkce.verifier
        ])
        let credential = try CareLinkConnectCredential.from(tokenResponse: data, configuration: configuration)
        profile = nil
        _ = try await loadProfile(credential)
        try store.save(credential)
    }

    func disconnect() {
        refreshTask?.cancel()
        refreshTask = nil
        profile = nil
        store.delete()
    }

    /// Latest periodic CareLink payload, unwrapped to the same shape the
    /// patient endpoint returns so one parser serves both connections.
    func latestPayload() async throws -> Data {
        var credential = try await validCredential()
        do {
            return try await fetchPayload(credential)
        } catch GlucoseSourceError.authenticationRequired {
            // The access token was rejected before its expiry: renew once.
            credential = try await refresh(credential)
            return try await fetchPayload(credential)
        }
    }

    private func fetchPayload(_ credential: CareLinkConnectCredential) async throws -> Data {
        let profile = try await loadProfile(credential)
        var body = ["username": profile.username]
        if profile.role.uppercased().contains("CARE_PARTNER") {
            body["role"] = "carepartner"
            body["patientId"] = profile.patientID
        } else {
            body["role"] = "patient"
        }
        let url = credential.configuration.baseURLCumulus.appendingPathComponent("display/message")
        let data = try await CareLinkConnectHTTP.request(url, method: "POST", token: credential.accessToken, json: body)
        return CareLinkConnectPayload.unwrapped(data)
    }

    private func loadProfile(_ credential: CareLinkConnectCredential) async throws -> Profile {
        if let profile { return profile }
        let base = credential.configuration.baseURLCareLink
        let userData = try await CareLinkConnectHTTP.request(
            base.appendingPathComponent("users/me"), method: "GET", token: credential.accessToken
        )
        guard let user = try JSONSerialization.jsonObject(with: userData) as? [String: Any],
              let role = user["role"] as? String,
              let username = CareLinkConnectToken.username(credential.accessToken) ?? (user["username"] as? String) else {
            throw GlucoseSourceError.invalidResponse
        }
        var patientID: String?
        if role.uppercased().contains("CARE_PARTNER") {
            let linksData = try await CareLinkConnectHTTP.request(
                base.appendingPathComponent("links/patients"), method: "GET", token: credential.accessToken
            )
            guard let patients = try JSONSerialization.jsonObject(with: linksData) as? [[String: Any]],
                  let first = patients.first,
                  let id = first["username"] as? String else {
                throw GlucoseSourceError.invalidResponse
            }
            patientID = id
        }
        let loaded = Profile(username: username, role: role, patientID: patientID)
        profile = loaded
        return loaded
    }

    private func validCredential() async throws -> CareLinkConnectCredential {
        guard let credential = store.read() else { throw GlucoseSourceError.authenticationRequired }
        guard credential.needsRefresh() else { return credential }
        return try await refresh(credential)
    }

    private func refresh(_ credential: CareLinkConnectCredential) async throws -> CareLinkConnectCredential {
        if let refreshTask { return try await refreshTask.value }
        let store = store
        let task = Task { () throws -> CareLinkConnectCredential in
            let data = try await CareLinkConnectHTTP.postForm(credential.configuration.tokenURL, fields: [
                "grant_type": "refresh_token",
                "client_id": credential.configuration.clientID,
                "refresh_token": credential.refreshToken
            ])
            let renewed = try CareLinkConnectCredential.from(
                tokenResponse: data,
                configuration: credential.configuration,
                previousRefreshToken: credential.refreshToken
            )
            try store.save(renewed)
            return renewed
        }
        refreshTask = task
        defer { refreshTask = nil }
        do {
            return try await task.value
        } catch GlucoseSourceError.authenticationRequired {
            // Refresh token revoked or expired: only now is the session over.
            store.delete()
            profile = nil
            throw GlucoseSourceError.authenticationRequired
        }
    }
}

enum CareLinkConnectPayload {
    /// The CareLink Connect endpoint wraps the patient data in `patientData`.
    static func unwrapped(_ data: Data) -> Data {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let patientData = root["patientData"] as? [String: Any],
              let unwrapped = try? JSONSerialization.data(withJSONObject: patientData) else { return data }
        return unwrapped
    }
}

enum CareLinkConnectHTTP {
    static func get(_ url: URL) async throws -> Data {
        try await request(url, method: "GET", token: nil)
    }

    static func postForm(_ url: URL, fields: [String: String]) async throws -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = fields.keys.sorted().map { key in
            let value = fields[key]!.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            return "\(key)=\(value)"
        }.joined(separator: "&")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await perform(request, isTokenEndpoint: true)
    }

    static func request(
        _ url: URL,
        method: String,
        token: String?,
        json: [String: String]? = nil
    ) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let json {
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return try await perform(request, isTokenEndpoint: false)
    }

    private static func perform(_ request: URLRequest, isTokenEndpoint: Bool) async throws -> Data {
        // Ephemeral: CareLink Connect uses bearer tokens only and must never
        // share cookies with the patient web session.
        let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GlucoseSourceError.unavailable }
        if expiresSession(status: http.statusCode, body: data, isTokenEndpoint: isTokenEndpoint) {
            CareLinkAuthTrace.shared.record("Connect \(isTokenEndpoint ? "renovació rebutjada" : "dades") \(CareLinkAuthTrace.endpoint(request.url!)) HTTP \(http.statusCode)")
            throw GlucoseSourceError.authenticationRequired
        }
        guard (200..<300).contains(http.statusCode) else { throw GlucoseSourceError.http(http.statusCode) }
        return data
    }

    /// Whether an answer ends the session (a token refusal deletes the stored credential).
    /// The token endpoint only ends it when Medtronic says the grant is invalid: a firewall
    /// or CDN 401/403 there is a passing error, not a revoked sign-in.
    static func expiresSession(status: Int, body: Data, isTokenEndpoint: Bool) -> Bool {
        if isTokenEndpoint { return [400, 401, 403].contains(status) && isInvalidGrant(body) }
        return status == 401 || status == 403
    }

    static func isInvalidGrant(_ data: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = root["error"] as? String else { return false }
        return ["invalid_grant", "unauthorized_client", "access_denied"].contains(error)
    }
}

struct CareLinkConnectCredentialStore: Sendable {
    private let service = "com.katibu.glycosport.carelink.connect"
    private let account = "oauth"

    func save(_ credential: CareLinkConnectCredential) throws {
        let data = try JSONEncoder().encode(credential)
        let identity: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let updated = SecItemUpdate(identity as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if updated == errSecSuccess { return }
        guard updated == errSecItemNotFound else { throw GlucoseSourceError.unavailable }
        var query = identity
        // Readable after the first unlock so background refreshes work while
        // the iPhone is locked; never synced off this device.
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        query[kSecValueData as String] = data
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else { throw GlucoseSourceError.unavailable }
    }

    func read() -> CareLinkConnectCredential? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(CareLinkConnectCredential.self, from: data)
    }

    func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
