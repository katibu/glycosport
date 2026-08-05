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

    func loginCapture() async -> (credential: CareLinkCredential, cookies: [CareLinkCookieMetadata])? {
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        guard let token = cookies.first(where: {
            $0.name == "auth_tmp_token" && $0.domain.hasSuffix("minimed.eu")
        })?.value else { return nil }
        let sessionCookies = cookies.filter {
            guard $0.domain.hasSuffix("minimed.eu") else { return false }
            let name = $0.name.lowercased()
            return $0.isHTTPOnly || name.contains("auth") || name.contains("session") ||
                name.contains("sso") || name == "application_language" || name == "application_country"
        }
        return (
            CareLinkCredential(token: token, cookies: sessionCookies.map(CareLinkCookie.init)),
            cookies.map(CareLinkCookieMetadata.init)
        )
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
                        Button("Cancel·lar") {
                            session.showsLogin = false
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Comprovar sessió") {
                            Task {
                                guard let capture = await browser.loginCapture() else {
                                    session.reportMissingBrowserSession()
                                    return
                                }
                                if await session.accept(
                                    credential: capture.credential,
                                    cookieMetadata: capture.cookies
                                ) {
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
