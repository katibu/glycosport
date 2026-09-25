import BackgroundTasks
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
final class GlycosportAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // iOS requires background task handlers before launch completes.
        BackgroundRefresh.register()
        return true
    }

    func application(
        _ application: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        AppURLRouter.shared.receive(url)
        return true
    }
}

/// Opportunistic CareLink updates while the app is not on screen. iOS decides
/// when (and whether) they run; the sync log records what actually happens.
enum BackgroundRefresh {
    static let identifier = "com.katibu.glycogephyra.refresh"

    private final class WorkHolder: @unchecked Sendable {
        var work: Task<Void, Never>?
    }

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            // Delivered on the main queue (`using: .main`), so the task never
            // crosses threads before `handle` takes ownership of it.
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated { handle(task) }
        }
    }

    @MainActor
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: SyncSchedule.uploadInterval)
        try? BGTaskScheduler.shared.submit(request)
    }

    @MainActor
    private static func handle(_ task: BGTask) {
        schedule()
        let holder = WorkHolder()
        task.expirationHandler = { holder.work?.cancel() }
        holder.work = Task { @MainActor in
            await AppModel.shared.performSync(trigger: .backgroundTask)
            task.setTaskCompleted(success: !Task.isCancelled)
        }
    }
}

@main
struct GlycosportApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(GlycosportAppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared
    @StateObject private var urlRouter = AppURLRouter.shared

    init() {
        // Navigation titles are UIKit-drawn; give them the same typeface.
        let appearance = UINavigationBar.appearance()
        if let large = UIFont(name: PlexFont.semibold, size: 34) {
            appearance.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large)]
        }
        if let inline = UIFont(name: PlexFont.semibold, size: 17) {
            appearance.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline)]
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                // App-wide, so sheets (CareLink sign-in) match as well.
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .font(.plex(.body))
                .onOpenURL { url in
                    urlRouter.receive(url)
                }
                .onReceive(urlRouter.$pendingURL.compactMap { $0 }) { url in
                    model.garminBridge.handleDeviceSelection(url: url)
                    urlRouter.pendingURL = nil
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        Task {
                            await model.careLinkSession.maintain()
                            await model.performSync(trigger: .appActive)
                        }
                    case .background:
                        BackgroundRefresh.schedule()
                    default:
                        break
                    }
                }
                .task {
                    // Follows CareLink's five-minute upload cycle while visible.
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(model.nextSyncDelay()))
                        guard !Task.isCancelled, scenePhase == .active else { continue }
                        await model.performSync(trigger: .foreground)
                    }
                }
        }
    }
}
