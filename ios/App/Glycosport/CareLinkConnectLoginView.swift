import SwiftUI
@preconcurrency import WebKit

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

/// Official Medtronic sign-in page (Auth0) inside a private web view. The
/// OAuth redirect is intercepted here; Glycosport never sees the password.
@MainActor
final class CareLinkConnectLoginModel: NSObject, ObservableObject, WKNavigationDelegate {
    enum Phase: Equatable { case loading, signingIn, exchanging, failed(String) }

    @Published private(set) var phase: Phase = .loading
    let webView: WKWebView
    private let pkce = CareLinkPKCE()
    private var configuration: CareLinkConnectConfiguration?
    private var onCode: ((String, CareLinkPKCE, CareLinkConnectConfiguration) async -> Bool)?
    private var didHandleRedirect = false

    override init() {
        // A private store, discarded afterwards.
        let configuration = WKWebViewConfiguration.careLink(dataStore: .nonPersistent())
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
    }

    func start(onCode: @escaping (String, CareLinkPKCE, CareLinkConnectConfiguration) async -> Bool) async {
        self.onCode = onCode
        phase = .loading
        do {
            let configuration = try await CareLinkConnectConfiguration.resolve()
            self.configuration = configuration
            // Stays in .loading (spinner) until the sign-in page has rendered.
            webView.load(URLRequest(url: configuration.authorizationURL(pkce: pkce)))
        } catch {
            phase = .failed(L10n.t(
                "No s’ha pogut obtenir la configuració de CareLink. Comprova la connexió.",
                "No se ha podido obtener la configuración de CareLink. Comprueba la conexión.",
                "CareLink configuration could not be loaded. Check your connection."
            ))
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url, handleRedirect(url) else {
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if phase == .loading { phase = .signingIn }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        // Some redirects to the custom scheme surface only as a failed load.
        if let url = (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL {
            _ = handleRedirect(url)
        }
    }

    private func handleRedirect(_ url: URL) -> Bool {
        guard let configuration else { return false }
        let code: String?
        do {
            code = try configuration.authorizationCode(from: url, expectedState: pkce.state)
        } catch {
            phase = .failed(L10n.t(
                "CareLink ha cancel·lat o rebutjat l’inici de sessió.",
                "CareLink ha cancelado o rechazado el inicio de sesión.",
                "CareLink cancelled or rejected the sign-in."
            ))
            return true
        }
        guard let code else { return false }
        guard !didHandleRedirect else { return true }
        didHandleRedirect = true
        phase = .exchanging
        Task {
            let succeeded = await onCode?(code, pkce, configuration) ?? false
            if !succeeded {
                phase = .failed(L10n.t(
                    "No s’ha pogut completar la connexió amb CareLink Connect. Si el teu compte és de pacient, potser cal un compte de Care Partner vinculat.",
                    "No se ha podido completar la conexión con CareLink Connect. Si tu cuenta es de paciente, quizá haga falta una cuenta de Care Partner vinculada.",
                    "The CareLink Connect connection could not be completed. If yours is a patient account, a linked Care Partner account may be required."
                ))
            }
        }
        return true
    }
}

struct CareLinkConnectLoginView: View {
    @ObservedObject var session: CareLinkSession
    @StateObject private var model = CareLinkConnectLoginModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                CareLinkConnectWebView(webView: model.webView)
                    .ignoresSafeArea(edges: .bottom)
                switch model.phase {
                case .loading, .exchanging:
                    ProgressView()
                        .controlSize(.large)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.background)
                case .failed(let message):
                    ContentUnavailableView {
                        Label("CareLink Connect", systemImage: "exclamationmark.triangle")
                            .font(.plex(.title2, .semibold))
                    } description: {
                        Text(message).font(.plex(.body))
                    } actions: {
                        Button(L10n.t("Tancar", "Cerrar", "Close")) { dismiss() }
                    }
                    .background(.background)
                case .signingIn:
                    EmptyView()
                }
            }
            .navigationTitle("CareLink Connect")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("Cancel·lar", "Cancelar", "Cancel")) { dismiss() }
                }
            }
        }
        .task {
            await model.start { code, pkce, configuration in
                let succeeded = await session.completeConnectSignIn(code: code, pkce: pkce, configuration: configuration)
                if succeeded { dismiss() }
                return succeeded
            }
        }
    }
}

private struct CareLinkConnectWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
