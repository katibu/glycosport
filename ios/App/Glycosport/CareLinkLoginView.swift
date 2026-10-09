import SwiftUI
import Security
import LocalAuthentication
@preconcurrency import WebKit

struct CareLinkSavedLogin: Codable, Equatable {
    let username: String
    let password: String
}

enum CareLinkSavedLoginError: Error {
    case encoding
    case accessControl
    case keychain(OSStatus)
    case invalidData
}

extension WKWebViewConfiguration {
    /// CareLink's website shows an "unsupported environment" page to in-app
    /// browsers. The system WebKit is the same engine as Safari, so identify as
    /// Mobile Safari: the default user agent plus Safari's version tokens.
    static func careLink(dataStore: WKWebsiteDataStore) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        let os = ProcessInfo.processInfo.operatingSystemVersion
        configuration.applicationNameForUserAgent = "Version/\(os.majorVersion).\(os.minorVersion) Mobile/15E148 Safari/604.1"
        return configuration
    }
}

final class CareLinkSavedLoginStore {
    private let service = "com.katibu.glycosport.carelink.login"
    private let account = "patient-login"

    var exists: Bool {
        var query = baseQuery
        query[kSecReturnData as String] = false
        let context = LAContext()
        context.interactionNotAllowed = true
        query[kSecUseAuthenticationContext as String] = context
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    func save(_ login: CareLinkSavedLogin) throws {
        guard let data = try? JSONEncoder().encode(login) else { throw CareLinkSavedLoginError.encoding }
        var accessError: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            .userPresence,
            &accessError
        ) else { throw CareLinkSavedLoginError.accessControl }

        SecItemDelete(baseQuery as CFDictionary)
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessControl as String] = access
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw CareLinkSavedLoginError.keychain(status) }
    }

    func read(prompt: String) throws -> CareLinkSavedLogin {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let context = LAContext()
        context.localizedReason = prompt
        query[kSecUseAuthenticationContext as String] = context
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { throw CareLinkSavedLoginError.keychain(status) }
        guard let data = result as? Data,
              let login = try? JSONDecoder().decode(CareLinkSavedLogin.self, from: data) else {
            throw CareLinkSavedLoginError.invalidData
        }
        return login
    }

    func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

@MainActor
final class CareLinkBrowserModel: NSObject, ObservableObject, WKNavigationDelegate {
    let webView: WKWebView
    @Published private(set) var completedNavigation = 0
    @Published private(set) var currentURL: URL?

    init(requiresFreshLogin: Bool = false) {
        // Credential verification must not inherit an old CareLink token. If it
        // did, "Check session" could accept the previous account without ever
        // testing the username and password that the user is trying to save.
        let configuration = WKWebViewConfiguration.careLink(dataStore: requiresFreshLogin ? .nonPersistent() : .default())
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self

        loadLogin()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        currentURL = webView.url
        completedNavigation += 1
    }

    func credential() async -> CareLinkStoredCredential? {
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        let token = cookies
            .filter {
                $0.name == "auth_tmp_token" &&
                    $0.domain.hasSuffix("minimed.eu") &&
                    CareLinkPatientToken.isValid($0.value)
            }
            .max {
                (CareLinkPatientToken.expiration($0.value) ?? .distantPast) <
                    (CareLinkPatientToken.expiration($1.value) ?? .distantPast)
            }?
            .value
        guard let token else { return nil }
        return CareLinkStoredCredential(token: token, cookies: cookies.map(CareLinkStoredCookie.init))
    }

    func discardTemporaryCredentialAndReload() async {
        let store = webView.configuration.websiteDataStore.httpCookieStore
        let cookies = await store.allCookies()
        for cookie in cookies where cookie.name == "auth_tmp_token" && cookie.domain.hasSuffix("minimed.eu") {
            await store.deleteCookie(cookie)
        }
        loadLogin()
    }

    private func loadLogin() {
        var components = URLComponents(string: "https://carelink.minimed.eu/patient/sso/login")!
        components.queryItems = [
            URLQueryItem(name: "country", value: "es"),
            URLQueryItem(name: "lang", value: "es")
        ]
        webView.load(URLRequest(url: components.url!))
    }

    /// Fills whichever Auth0/CareLink login step is currently visible. It is
    /// submitted automatically only when the page has no reCAPTCHA: attempting
    /// to submit before the user solves it leaves CareLink's form unusable.
    /// The saved login is only ever typed into Medtronic's own pages (CareLink and its sign-in host).
    nonisolated static func isCareLinkHost(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased(), url?.scheme == "https" else { return false }
        return ["minimed.eu", "minimed.com", "medtronic.com"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    func fillAndSubmit(login: CareLinkSavedLogin) async throws -> String? {
        guard Self.isCareLinkHost(webView.url) else { return nil }
        let username = try Self.javascriptLiteral(login.username)
        let password = try Self.javascriptLiteral(login.password)
        let script = """
        (() => {
          const visible = element => element && !element.disabled &&
            element.type !== 'hidden' && element.getClientRects().length > 0;
          const firstVisible = selector => Array.from(document.querySelectorAll(selector)).find(visible);
          const user = firstVisible('input[name="username"], input[name="email"], input[type="email"], input[autocomplete="username"]');
          const pass = firstVisible('input[name="password"], input[type="password"], input[autocomplete="current-password"]');
          if (!user && !pass) return null;
          const setValue = (element, value) => {
            const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
            setter.call(element, value);
            element.dispatchEvent(new Event('input', { bubbles: true }));
            element.dispatchEvent(new Event('change', { bubbles: true }));
            element.dispatchEvent(new Event('blur', { bubbles: true }));
          };
          if (user) setValue(user, \(username));
          if (pass) setValue(pass, \(password));

          const form = (pass || user).form || (pass || user).closest('form');
          const hasRecaptcha = Boolean(
            document.querySelector(
              '.g-recaptcha, iframe[src*="recaptcha"], iframe[title*="reCAPTCHA"], textarea[name="g-recaptcha-response"]'
            )
          );
          const submit = form && Array.from(form.querySelectorAll(
            'button[type="submit"], input[type="submit"], button[name="action"], button:not([type="button"])'
          )).find(visible);
          const baseStage = user && pass ? 'credentials' : (pass ? 'password' : 'username');
          const stage = hasRecaptcha ? baseStage + '-recaptcha' : baseStage;
          if (!hasRecaptcha) {
            window.setTimeout(() => {
              if (submit) submit.click();
              else if (form && form.requestSubmit) form.requestSubmit();
              else if (form) form.submit();
            }, 150);
          }
          return stage;
        })();
        """
        return try await webView.evaluateJavaScript(script) as? String
    }

    private static func javascriptLiteral(_ value: String) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: [value])
        guard var encoded = String(data: data, encoding: .utf8) else {
            throw CareLinkSavedLoginError.encoding
        }
        encoded.removeFirst()
        encoded.removeLast()
        return encoded
    }
}

struct CareLinkLoginView: View {
    @ObservedObject var session: CareLinkSession
    let pendingLogin: CareLinkSavedLogin?
    let onValidated: (() -> Void)?
    @StateObject private var browser = CareLinkBrowserModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showsBrowser = false
    @State private var autofillError: String?
    @State private var isChecking = false
    @State private var automaticLogin: CareLinkSavedLogin?
    @State private var submittedStages = Set<String>()
    @State private var didCompleteLogin = false

    init(
        session: CareLinkSession,
        pendingLogin: CareLinkSavedLogin? = nil,
        onValidated: (() -> Void)? = nil
    ) {
        self.session = session
        self.pendingLogin = pendingLogin
        self.onValidated = onValidated
        _browser = StateObject(
            wrappedValue: CareLinkBrowserModel(requiresFreshLogin: pendingLogin != nil)
        )
    }

    var body: some View {
        NavigationStack {
            Group {
                if showsBrowser {
                    VStack(spacing: 0) {
                        if pendingLogin != nil || session.hasSavedLogin {
                            Button {
                                Task {
                                    do {
                                        let login = try pendingLogin ?? session.savedLoginForUse()
                                        automaticLogin = login
                                        submittedStages.removeAll()
                                        await processCurrentPage()
                                    } catch {
                                        autofillError = L10n.t(
                                            "No s’han pogut emplenar les dades. Comprova que el formulari de CareLink sigui visible.",
                                            "No se han podido rellenar los datos. Comprueba que el formulario de CareLink sea visible.",
                                            "The saved details could not be filled. Make sure the CareLink form is visible."
                                        )
                                    }
                                }
                            } label: {
                                Label(
                                    pendingLogin == nil
                                        ? L10n.t("Tornar a usar les dades desades", "Volver a usar los datos guardados", "Use saved details again")
                                        : L10n.t("Tornar a comprovar les dades", "Volver a comprobar los datos", "Verify details again"),
                                    systemImage: "faceid"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .foregroundStyle(Theme.background)
                            .padding(.vertical, 8)
                        }
                        if let autofillError {
                            Text(autofillError)
                                .font(.plex(.footnote))
                                .foregroundStyle(.red)
                                .padding(.horizontal)
                        }
                        if isChecking {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(L10n.t(
                                    "Comprovant les dades amb CareLink…",
                                    "Comprobando los datos con CareLink…",
                                    "Checking the details with CareLink…"
                                ))
                            }
                            .font(.plex(.footnote))
                            .padding(.vertical, 8)
                        }
                        CareLinkWebView(webView: browser.webView)
                            .ignoresSafeArea(edges: .bottom)
                    }
                } else {
                    ContentUnavailableView {
                        Label("CareLink", systemImage: "person.crop.circle.badge.key")
                            .font(.plex(.title2, .semibold))
                    } description: {
                        Text(L10n.t(
                            "Cal connectar CareLink per obtenir les lectures. Glycosport obrirà el web oficial de Medtronic.",
                            "Es necesario conectar CareLink para obtener las lecturas. Glycosport abrirá la web oficial de Medtronic.",
                            "Connect CareLink to retrieve readings. Glycosport will open Medtronic’s official website."
                        ))
                        .font(.plex(.body))
                    } actions: {
                        Button(L10n.t("Obrir CareLink", "Abrir CareLink", "Open CareLink")) {
                            showsBrowser = true
                        }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Theme.background)
                    }
                }
            }
                .navigationTitle("CareLink")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L10n.t("Cancel·lar", "Cancelar", "Cancel")) {
                            session.showsLogin = false
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.t("Comprovar sessió", "Comprobar sesión", "Check session")) {
                            Task {
                                isChecking = true
                                defer { isChecking = false }
                                guard let credential = await browser.credential() else {
                                    session.reportMissingBrowserSession()
                                    return
                                }
                                if await session.accept(credential: credential) {
                                    if let pendingLogin {
                                        do {
                                            try session.saveLogin(
                                                username: pendingLogin.username,
                                                password: pendingLogin.password
                                            )
                                        } catch {
                                            autofillError = L10n.t(
                                                "CareLink ha acceptat les dades, però no s’han pogut desar al Keychain.",
                                                "CareLink ha aceptado los datos, pero no se han podido guardar en el Llavero.",
                                                "CareLink accepted the details, but they could not be saved to Keychain."
                                            )
                                            return
                                        }
                                    }
                                    onValidated?()
                                    dismiss()
                                }
                            }
                        }
                        .disabled(!showsBrowser || isChecking)
                    }
                }
                .onAppear {
                    if pendingLogin != nil || session.hasSavedLogin {
                        showsBrowser = true
                        prepareAutomaticLogin()
                    }
                }
                .task(id: browser.completedNavigation) {
                    guard showsBrowser else { return }
                    await processCurrentPage()
                }
        }
    }

    private func prepareAutomaticLogin() {
        guard automaticLogin == nil else { return }
        do {
            automaticLogin = try pendingLogin ?? session.savedLoginForUse()
            autofillError = nil
            Task { await processCurrentPage() }
        } catch {
            autofillError = L10n.t(
                "No s’han pogut carregar automàticament les dades desades.",
                "No se han podido cargar automáticamente los datos guardados.",
                "The saved details could not be loaded automatically."
            )
        }
    }

    private func processCurrentPage() async {
        guard !didCompleteLogin, !isChecking else { return }

        // The token cookie can appear on a short-lived intermediate page. Read
        // it before trying to identify another page as a new login form.
        if let credential = await browser.credential() {
            await completeLogin(with: credential)
            return
        }

        guard let automaticLogin else { return }
        do {
            guard let stage = try await browser.fillAndSubmit(login: automaticLogin) else { return }
            let page = browser.currentURL?.absoluteString ?? "unknown"
            let submissionKey = "\(page)|\(stage)"
            guard submittedStages.insert(submissionKey).inserted else {
                autofillError = L10n.t(
                    "CareLink ha tornat al mateix pas d’identificació. Comprova les dades desades.",
                    "CareLink ha vuelto al mismo paso de identificación. Comprueba los datos guardados.",
                    "CareLink returned to the same sign-in step. Check the saved details."
                )
                return
            }
            autofillError = nil
        } catch {
            autofillError = L10n.t(
                "No s’ha pogut completar automàticament la identificació de CareLink.",
                "No se ha podido completar automáticamente la identificación de CareLink.",
                "CareLink sign-in could not be completed automatically."
            )
        }
    }

    private func completeLogin(with credential: CareLinkStoredCredential) async {
        guard !didCompleteLogin else { return }
        isChecking = true
        defer { isChecking = false }
        guard await session.accept(credential: credential) else {
            // A JWT can still be locally unexpired while CareLink has revoked
            // its server session. Remove only that temporary token and restart
            // the official login; the saved username/password remain intact.
            await browser.discardTemporaryCredentialAndReload()
            return
        }

        if let pendingLogin {
            do {
                try session.saveLogin(username: pendingLogin.username, password: pendingLogin.password)
            } catch {
                autofillError = L10n.t(
                    "CareLink ha acceptat les dades, però no s’han pogut desar al Keychain.",
                    "CareLink ha aceptado los datos, pero no se han podido guardar en el Llavero.",
                    "CareLink accepted the details, but they could not be saved to Keychain."
                )
                return
            }
        }
        didCompleteLogin = true
        onValidated?()
        dismiss()
    }
}

private struct CareLinkWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
