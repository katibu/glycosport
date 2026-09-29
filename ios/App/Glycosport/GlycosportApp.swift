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
    static let identifier = "com.katibu.glycosport.refresh"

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
        // Navigation titles and bar buttons are drawn by UIKit, outside
        // SwiftUI's font environment; give them the same typeface.
        guard let large = UIFont(name: PlexFont.semibold, size: 34),
              let inline = UIFont(name: PlexFont.semibold, size: 17),
              let button = UIFont(name: PlexFont.regular, size: 17) else { return }
        let largeFont = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large)
        let inlineFont = UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline)
        let buttonFont = UIFontMetrics(forTextStyle: .body).scaledFont(for: button)

        let bar = UINavigationBarAppearance()
        bar.configureWithTransparentBackground()
        bar.largeTitleTextAttributes = [.font: largeFont]
        bar.titleTextAttributes = [.font: inlineFont]
        for style in [bar.buttonAppearance, bar.backButtonAppearance, bar.doneButtonAppearance] {
            style.normal.titleTextAttributes = [.font: buttonFont]
        }
        let scrolled = bar.copy()
        scrolled.configureWithDefaultBackground()
        scrolled.largeTitleTextAttributes = bar.largeTitleTextAttributes
        scrolled.titleTextAttributes = bar.titleTextAttributes
        scrolled.buttonAppearance = bar.buttonAppearance
        scrolled.backButtonAppearance = bar.backButtonAppearance
        scrolled.doneButtonAppearance = bar.doneButtonAppearance

        let navigation = UINavigationBar.appearance()
        navigation.scrollEdgeAppearance = bar
        navigation.standardAppearance = scrolled
        navigation.compactAppearance = scrolled
        UISegmentedControl.appearance().setTitleTextAttributes([.font: UIFontMetrics(forTextStyle: .footnote).scaledFont(for: UIFont(name: PlexFont.medium, size: 13) ?? button)], for: .normal)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                // App-wide, so sheets (CareLink sign-in) match as well.
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                // Every "on" switch is green, like the saved sign-in indicator.
                .toggleStyle(SwitchToggleStyle(tint: .green))
                .font(.plex(.body))
                .onOpenURL { url in
                    urlRouter.receive(url)
                }
                .onReceive(urlRouter.$pendingURL.compactMap { $0 }) { url in
                    // A shared or opened .fit/.zip file, otherwise Garmin Connect's reply.
                    if url.isFileURL {
                        model.importFIT(from: url)
                    } else {
                        model.garminBridge.handleDeviceSelection(url: url)
                    }
                    urlRouter.pendingURL = nil
                }
                .alert(
                    L10n.t("Importació FIT", "Importación FIT", "FIT import"),
                    isPresented: Binding(get: { model.fitImportMessage != nil }, set: { if !$0 { model.fitImportMessage = nil } })
                ) {
                    Button("OK", role: .cancel) { model.fitImportMessage = nil }
                } message: {
                    Text(model.fitImportMessage ?? "")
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
