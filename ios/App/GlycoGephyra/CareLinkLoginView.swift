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

final class CareLinkSavedLoginStore {
    private let service = "com.katibu.glycogephyra.carelink.login"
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
final class CareLinkBrowserModel: ObservableObject {
    let webView: WKWebView

    init(requiresFreshLogin: Bool = false) {
        let configuration = WKWebViewConfiguration()
        // Credential verification must not inherit an old CareLink token. If it
        // did, "Check session" could accept the previous account without ever
        // testing the username and password that the user is trying to save.
        configuration.websiteDataStore = requiresFreshLogin ? .nonPersistent() : .default()
        webView = WKWebView(frame: .zero, configuration: configuration)

        var components = URLComponents(string: "https://carelink.minimed.eu/patient/sso/login")!
        components.queryItems = [
            URLQueryItem(name: "country", value: "es"),
            URLQueryItem(name: "lang", value: "es")
        ]
        webView.load(URLRequest(url: components.url!))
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

    func fill(login: CareLinkSavedLogin) async throws -> Bool {
        let username = try Self.javascriptLiteral(login.username)
        let password = try Self.javascriptLiteral(login.password)
        let script = """
        (() => {
          const user = document.querySelector('input[name="username"], input[name="email"], input[type="email"], input[autocomplete="username"]');
          const pass = document.querySelector('input[name="password"], input[type="password"], input[autocomplete="current-password"]');
          if (!user || !pass) return false;
          const setValue = (element, value) => {
            const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
            setter.call(element, value);
            element.dispatchEvent(new Event('input', { bubbles: true }));
            element.dispatchEvent(new Event('change', { bubbles: true }));
          };
          setValue(user, \(username));
          setValue(pass, \(password));
          return true;
        })();
        """
        return try await webView.evaluateJavaScript(script) as? Bool ?? false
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
                                        let filled = try await browser.fill(login: login)
                                        autofillError = filled ? nil : L10n.t(
                                            "Espera que aparegui el formulari de CareLink i torna-ho a provar.",
                                            "Espera a que aparezca el formulario de CareLink y vuelve a intentarlo.",
                                            "Wait for the CareLink form to appear and try again."
                                        )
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
                                        ? L10n.t("Emplenar dades desades", "Rellenar datos guardados", "Fill saved details")
                                        : L10n.t("Emplenar dades per comprovar", "Rellenar datos para comprobar", "Fill details to verify"),
                                    systemImage: "faceid"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.vertical, 8)
                        }
                        if let autofillError {
                            Text(autofillError)
                                .font(.footnote)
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
                            .font(.footnote)
                            .padding(.vertical, 8)
                        }
                        CareLinkWebView(webView: browser.webView)
                            .ignoresSafeArea(edges: .bottom)
                    }
                } else {
                    ContentUnavailableView {
                        Label("CareLink", systemImage: "person.crop.circle.badge.key")
                    } description: {
                        Text(L10n.t(
                            "Cal connectar CareLink per obtenir les lectures. GlycoGephyra obrirà el web oficial de Medtronic.",
                            "Es necesario conectar CareLink para obtener las lecturas. GlycoGephyra abrirá la web oficial de Medtronic.",
                            "Connect CareLink to retrieve readings. GlycoGephyra will open Medtronic’s official website."
                        ))
                    } actions: {
                        Button(L10n.t("Obrir CareLink", "Abrir CareLink", "Open CareLink")) {
                            showsBrowser = true
                        }
                        .buttonStyle(.borderedProminent)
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
                    if pendingLogin != nil { showsBrowser = true }
                }
        }
    }
}

private struct CareLinkWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
