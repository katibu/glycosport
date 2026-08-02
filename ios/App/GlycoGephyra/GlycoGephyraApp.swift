import SwiftUI
import UIKit

@MainActor
final class AppURLRouter: ObservableObject {
    static let shared = AppURLRouter()
    @Published var pendingURL: URL?

    func receive(_ url: URL) {
        pendingURL = url
    }
}

@MainActor
final class GlycoGephyraAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        AppURLRouter.shared.receive(url)
        return true
    }
}

@main
struct GlycoGephyraApp: App {
    @UIApplicationDelegateAdaptor(GlycoGephyraAppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @StateObject private var urlRouter = AppURLRouter.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .onOpenURL { url in
                    urlRouter.receive(url)
                }
                .onReceive(urlRouter.$pendingURL.compactMap { $0 }) { url in
                    model.garminBridge.handleDeviceSelection(url: url)
                    urlRouter.pendingURL = nil
                }
        }
    }
}
