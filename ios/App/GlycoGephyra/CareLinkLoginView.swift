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

    init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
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

    func fill(login: CareLinkSavedLogin) async throws {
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
        _ = try await webView.evaluateJavaScript(script)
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
    @StateObject private var browser = CareLinkBrowserModel()
    @Environment(\.dismiss) private var dismiss
    @State private var showsBrowser = false
    @State private var autofillError: String?

    var body: some View {
        NavigationStack {
            Group {
                if showsBrowser {
                    VStack(spacing: 0) {
                        if session.hasSavedLogin {
                            Button {
                                Task {
                                    do {
                                        let login = try session.savedLoginForUse()
                                        try await browser.fill(login: login)
                                        autofillError = nil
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
                                    L10n.t("Emplenar dades desades", "Rellenar datos guardados", "Fill saved details"),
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
                                guard let credential = await browser.credential() else {
                                    session.reportMissingBrowserSession()
                                    return
                                }
                                if await session.accept(credential: credential) {
                                    dismiss()
                                }
                            }
                        }
                        .disabled(!showsBrowser)
                    }
                }
        }
    }
}

private struct CareLinkWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
