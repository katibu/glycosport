import Foundation
import Network

/// What started a CareLink update. Recorded to measure how often iOS lets
/// Glycosport run while it is not on screen.
enum SyncTrigger: String, Codable, CaseIterable, Sendable {
    case foreground, appActive, backgroundTask, garminRequest, glanceRequest, manual

    var label: String {
        switch self {
        case .foreground: L10n.t("Automàtica", "Automática", "Automatic")
        case .appActive: L10n.t("En obrir l’app", "Al abrir la app", "App opened")
        case .backgroundTask: L10n.t("Segon pla (iOS)", "Segundo plano (iOS)", "Background (iOS)")
        case .garminRequest: L10n.t("Petició del Garmin", "Petición del Garmin", "Garmin request")
        case .glanceRequest: L10n.t("Glance oberta", "Glance abierta", "Glance opened")
        case .manual: L10n.t("Manual", "Manual", "Manual")
        }
    }

    /// The watch asked and is waiting for an answer.
    var isWatchRequest: Bool { self == .garminRequest || self == .glanceRequest }
}

enum SyncOutcome: String, Codable, Sendable {
    case newReading, unchanged, offline, authenticationRequired, failed, skipped
    /// A diagnostic line (Garmin's answer, a watch entry): not an update attempt,
    /// so it never counts as a success or hides the last failure.
    case note
}

/// One update attempt. Deliberately holds no glucose values or identifiers:
/// only timing, so the log can be shared to diagnose background behavior.
struct SyncEvent: Codable, Equatable, Identifiable, Sendable {
    var id: Date { date }
    let date: Date
    let trigger: SyncTrigger
    let inBackground: Bool
    let outcome: SyncOutcome
    /// Age of the newest reading when it was received.
    let readingAgeSeconds: Int?
    let latencyMilliseconds: Int?
    let sentToGarmin: Bool
    /// Why a request failed (step, endpoint, HTTP code, token time left).
    /// Optional so logs written by earlier versions still decode.
    var detail: String? = nil
}

@MainActor
final class SyncLog: ObservableObject {
    static let capacity = 500
    @Published private(set) var events: [SyncEvent] = []
    private let url: URL

    init(url: URL = SyncLog.defaultURL) {
        self.url = url
        if let data = try? Data(contentsOf: url),
           let stored = try? JSONDecoder().decode([SyncEvent].self, from: data) {
            events = stored
        }
    }

    func append(_ event: SyncEvent) {
        events.append(event)
        if events.count > Self.capacity { events.removeFirst(events.count - Self.capacity) }
        persist()
    }

    func clear() {
        events = []
        persist()
    }

    var summary: SyncSummary { SyncSummary(events: events) }

    /// CSV for sharing. Contains timing only.
    var csv: String {
        let formatter = ISO8601DateFormatter()
        let rows = events.map { event in
            [
                formatter.string(from: event.date),
                event.trigger.rawValue,
                event.inBackground ? "background" : "foreground",
                event.outcome.rawValue,
                event.readingAgeSeconds.map(String.init) ?? "",
                event.latencyMilliseconds.map(String.init) ?? "",
                event.sentToGarmin ? "1" : "0",
                "\"" + (event.detail ?? "").replacingOccurrences(of: "\"", with: "'") + "\""
            ].joined(separator: ",")
        }
        return (["date,trigger,state,outcome,reading_age_s,latency_ms,sent_to_garmin,detail"] + rows).joined(separator: "\n")
    }

    private func persist() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(events) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // Same folder as the rest of the app data (kept under its original name).
    static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Glycosport", isDirectory: true)
            .appendingPathComponent("sync-log-v1.json")
    }
}

struct SyncSummary: Equatable {
    let total: Int
    let background: Int
    let backgroundSucceeded: Int
    let medianReadingAgeSeconds: Int?
    /// Longest interval without a successful update, the figure that matters
    /// for a watch that must not show old data as current.
    let longestGapSeconds: Int?

    init(events: [SyncEvent]) {
        total = events.count
        let backgroundEvents = events.filter(\.inBackground)
        background = backgroundEvents.count
        backgroundSucceeded = backgroundEvents.filter { [.newReading, .unchanged].contains($0.outcome) }.count
        let ages = events.compactMap(\.readingAgeSeconds).sorted()
        medianReadingAgeSeconds = ages.isEmpty ? nil : ages[ages.count / 2]
        let successes = events.filter { [.newReading, .unchanged].contains($0.outcome) }.map(\.date).sorted()
        longestGapSeconds = zip(successes, successes.dropFirst())
            .map { Int($1.timeIntervalSince($0)) }
            .max()
    }
}

enum SyncSchedule {
    static let uploadInterval: TimeInterval = 5 * 60
    /// Time MiniMed Mobile usually needs to upload a new reading to CareLink.
    static let uploadMargin: TimeInterval = 45

    /// Delay until the next foreground update: just after the next expected
    /// CareLink upload, with exponential backoff after failures.
    static func nextDelay(lastUpload: Date?, now: Date, consecutiveFailures: Int) -> TimeInterval {
        if consecutiveFailures > 0 {
            return min(uploadInterval, 60 * pow(2, Double(consecutiveFailures - 1)))
        }
        guard let lastUpload else { return uploadInterval }
        var next = lastUpload.addingTimeInterval(uploadInterval + uploadMargin)
        if next <= now {
            let missedCycles = (now.timeIntervalSince(next) / uploadInterval).rounded(.down) + 1
            next = next.addingTimeInterval(missedCycles * uploadInterval)
        }
        return max(60, min(uploadInterval, next.timeIntervalSince(now)))
    }
}

/// Network reachability, so an update without coverage is recorded as
/// "offline" and the UI can explain why data is not arriving.
@MainActor
final class ConnectivityMonitor: ObservableObject {
    @Published private(set) var isOnline = true
    /// "wifi", "dades mòbils", plus "dades reduïdes" when Low Data Mode is on: written next to a
    /// failed request in the sync log. iOS only knows the phone is on a network, not that the
    /// network reaches the Internet, so a weak signal shows up as timeouts, not as offline.
    private(set) var network = ""
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let kind = path.usesInterfaceType(.wifi) ? "wifi"
                : path.usesInterfaceType(.cellular) ? L10n.t("dades mòbils", "datos móviles", "mobile data")
                : L10n.t("altra xarxa", "otra red", "other network")
            let network = kind + (path.isConstrained ? " · " + L10n.t("dades reduïdes", "datos reducidos", "Low Data Mode") : "")
            Task { @MainActor in
                self?.isOnline = online
                self?.network = network
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.katibu.glycosport.connectivity"))
    }

    deinit { monitor.cancel() }
}
