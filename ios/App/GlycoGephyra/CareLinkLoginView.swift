import SwiftUI
@preconcurrency import WebKit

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
}

struct CareLinkLoginView: View {
    @ObservedObject var session: CareLinkSession
    @StateObject private var browser = CareLinkBrowserModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CareLinkWebView(webView: browser.webView)
                .ignoresSafeArea(edges: .bottom)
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
