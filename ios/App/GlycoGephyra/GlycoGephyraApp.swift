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
    @Environment(\.scenePhase) private var scenePhase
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
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    Task {
                        await model.careLinkSession.maintain()
                        if model.careLinkSession.status == .connected {
                            _ = await model.refreshFromCareLink()
                        }
                    }
                }
                .task {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(30 * 60))
                        guard !Task.isCancelled, scenePhase == .active else { continue }
                        await model.careLinkSession.maintain()
                        if model.careLinkSession.status == .connected {
                            _ = await model.refreshFromCareLink()
                        }
                    }
                }
        }
    }
}
