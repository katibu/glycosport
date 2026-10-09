import Foundation
import Combine
import UIKit

@MainActor
final class AppModel: ObservableObject {
    /// Shared so iOS background tasks reach the same state as the UI.
    static let shared = AppModel()
    static let displayUnitKey = "display.unit"
    static let garminAutoSendKey = "garmin.autoSend"

    @Published private(set) var reading: GlucoseReading?
    @Published private(set) var readingHistory: [GlucoseSample] = []
    @Published private(set) var careLinkMetrics: CareLinkMetrics?
    @Published private(set) var careLinkHistoryRange: ClosedRange<Date>?
    @Published private(set) var careLinkHistoryRequestedRange: ClosedRange<Date>?
    @Published private(set) var careLinkHistoryCount = 0
    @Published private(set) var sourceName = L10n.t("Dades fictícies", "Datos ficticios", "Sample data")
    @Published private(set) var lastError: String?
    @Published private(set) var careLinkIsLoading = false
    @Published private(set) var careLinkHistoryIsLoading = false
    @Published private(set) var careLinkHistoryMessage: String?
    /// Outcome of the last FIT import, shown as an alert.
    @Published var fitImportMessage: String?
    /// Title of the import alert: FIT import or sessions import.
    @Published var importAlertTitle = ""

    let garminBridge = GarminBridge()
    let careLinkSession = CareLinkSession()
    let activityLog = ActivityLog()
    let syncLog = SyncLog()
    let connectivity = ConnectivityMonitor()
    let health = HealthExport()
    private var consecutiveSyncFailures = 0
    private var lastCareLinkFetchAt: Date?
    /// Last reading handed to the watch, to avoid resending an identical one.
    private var lastGarminDelivery: (reading: Date, at: Date)?
    private var lastGarminRefreshRequestAt: Date?
    /// A watch request arrived while CareLink was already being queried:
    /// answer it with that query's result instead of dropping it.
    private var watchReplyPending = false
    private var lastSessionReconciliationAt: Date?
    private let fullHistorySyncKey = "carelink.full-history-sync.v1"
    private var cancellables = Set<AnyCancellable>()

    init() {
        Publishers.Merge5(
            activityLog.objectWillChange,
            careLinkSession.objectWillChange,
            garminBridge.objectWillChange,
            syncLog.objectWillChange,
            connectivity.objectWillChange
        )
        .sink { [weak self] _ in self?.objectWillChange.send() }
        .store(in: &cancellables)
        health.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        // Session CH/insulin entries are mirrored to Apple Health when enabled.
        activityLog.$interventions
            .sink { [weak self] interventions in
                Task { await self?.health.sync(interventions: interventions) }
            }
            .store(in: &cancellables)
        garminBridge.onRefreshRequested = { [weak self] source in
            Task { @MainActor in
                guard let self else { return }
                let now = Date()
                // Opening the glance is an explicit request: it always asks
                // CareLink again (the watch already throttles it to one per 10 s).
                let isGlance = source == "glance"
                // Updating a Connect IQ app can activate it again and emit another
                // refresh command. Ignore that echo so it cannot create a send loop.
                guard isGlance || self.garminBridge.status != .sending,
                      self.lastGarminRefreshRequestAt.map({ now.timeIntervalSince($0) > 5 }) ?? true else { return }
                self.lastGarminRefreshRequestAt = now
                await self.performSync(trigger: isGlance ? .glanceRequest : .garminRequest)
            }
        }
        garminBridge.onActivitySample = { [weak self] payload in
            guard let self else { return }
            self.activityLog.append(payload: payload, glucoseReading: self.reading, careLinkMetrics: self.careLinkMetrics)
        }
        garminBridge.onIntervention = { [weak self] payload in
            guard let self else { return }
            let before = self.activityLog.interventions.count
            self.activityLog.addGarminIntervention(payload: payload)
            // Diagnostic: every CH/insulin entry from the watch is visible in the sync log.
            let stored = self.activityLog.interventions.count > before
            self.log(.garminRequest, UIApplication.shared.applicationState == .background, .unchanged,
                     detail: L10n.t("Anotació del rellotge", "Anotación del reloj", "Watch entry") + ": "
                        + "\(payload["kind"] ?? "?") \(payload["amount"] ?? "?") · "
                        + (stored ? L10n.t("desada", "guardada", "saved") : L10n.t("descartada", "descartada", "discarded")),
                     now: Date())
        }
        Task {
            await careLinkSession.restore()
            #if DEBUG
            if Self.demoConnected { careLinkSession.demoConnect() }
            #endif
        }
        #if DEBUG
        // Simulator screenshots: CareLink, the source and the watch as they look when everything works.
        if Self.demoConnected {
            sourceName = "CareLink"
            garminBridge.demoConnect(device: "Enduro 3")
        }
        // Simulator screenshots without a CareLink account.
        if ProcessInfo.processInfo.arguments.contains("-demoReading") {
            showDemoReading()
        }
        if ProcessInfo.processInfo.arguments.contains("-demoSession") {
            addDemoSession()
        }
        // A full JSON export placed in Documents (the web page's demo ride and 24 h of glucose).
        if ProcessInfo.processInfo.arguments.contains("-demoImport"),
           let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
           let data = try? Data(contentsOf: docs.appendingPathComponent("glycosport-demo.json")) {
            _ = try? activityLog.importExport(data)
        }
        #endif
    }

    func sendToGarmin() {
        if let reading { lastGarminDelivery = (reading.sourceTimestamp, Date()) }
        guard let reading else {
            lastError = L10n.t("Encara no hi ha cap lectura.", "Todavía no hay ninguna lectura.", "There is no reading yet.")
            return
        }
        garminBridge.send(reading, history: readingHistory, metrics: careLinkMetrics)
    }

    #if DEBUG
    static let demoConnected = ProcessInfo.processInfo.arguments.contains("-demoConnected")
    #endif

    @discardableResult
    func refreshFromCareLink() async -> Bool {
        #if DEBUG
        if Self.demoConnected { return true }   // no CareLink account in the simulator
        #endif
        guard !careLinkIsLoading else { return false }
        careLinkIsLoading = true
        lastError = nil
        defer { careLinkIsLoading = false }
        do {
            let snapshot = try await careLinkSession.latestSnapshot()
            reading = displayed(snapshot.reading)
            readingHistory = snapshot.history
            careLinkHistoryCount = snapshot.history.count
            careLinkHistoryRange = snapshot.history.first.flatMap { first in
                snapshot.history.last.map { first.timestamp...$0.timestamp }
            }
            activityLog.recordGlucose(snapshot.history, current: snapshot.reading)
            careLinkMetrics = snapshot.metrics
            sourceName = "CareLink"
            lastError = nil
            // Only real CareLink readings reach Apple Health, never sample data.
            let current = GlucoseSample(timestamp: snapshot.reading.sourceTimestamp, glucose: snapshot.reading.glucose)
            Task { [weak self] in
                await self?.health.export(glucose: snapshot.history + [current])
            }
            Task { [weak self] in
                await self?.syncThirtyDayCareLinkHistoryIfNeeded()
            }
            return true
        } catch CareLinkAPIError.authenticationRequired {
            lastError = L10n.t("La sessió de CareLink ha caducat. Torna-la a connectar.", "La sesión de CareLink ha caducado. Vuelve a conectarla.", "The CareLink session has expired. Connect it again.")
        } catch CareLinkAPIError.http(let status) {
            lastError = L10n.t("CareLink ha retornat un error HTTP", "CareLink ha devuelto un error HTTP", "CareLink returned HTTP error") + " \(status)."
        } catch let error as URLError {
            // Night-time failures in the log were 20 s timeouts, not bad data.
            lastError = error.code == .timedOut
                ? L10n.t("CareLink no ha respost en 20 s; es tornarà a provar.", "CareLink no ha respondido en 20 s; se volverá a intentar.", "CareLink did not answer within 20 s; it will retry.")
                : L10n.t("No s’ha pogut arribar a CareLink", "No se ha podido llegar a CareLink", "CareLink could not be reached") + " (URLError \(error.code.rawValue))."
        } catch CareLinkAPIError.invalidReading(let diagnostic) {
            lastError = L10n.t("CareLink no ha retornat una lectura interpretable.", "CareLink no ha devuelto una lectura interpretable.", "CareLink did not return a readable value.") + " \(diagnostic)"
        } catch {
            lastError = L10n.t("CareLink no ha retornat una lectura de glucosa vàlida.", "CareLink no ha devuelto una lectura de glucosa válida.", "CareLink did not return a valid glucose reading.")
        }
        return false
    }

    func refreshCareLinkAndSend() async {
        await performSync(trigger: .manual)
    }

    /// Single entry point for every CareLink update that may reach the watch.
    /// New readings go to Garmin automatically; each attempt is logged with
    /// timing only, to measure how iOS schedules the app in the background.
    @discardableResult
    func performSync(trigger: SyncTrigger, now: Date = Date()) async -> SyncOutcome {
        guard !careLinkIsLoading else {
            if trigger.isWatchRequest { watchReplyPending = true }
            return .skipped
        }
        let inBackground = UIApplication.shared.applicationState == .background
        // A watch request wakes the app for only a few seconds. Without extra
        // time iOS suspends it mid-request and the answer arrives minutes
        // later (seen as 7-25 min latencies in the sync log).
        let backgroundTime = BackgroundTime(active: inBackground)
        defer { backgroundTime.end() }
        let status = careLinkSession.status
        guard status != .disconnected, status != .sessionExpired else {
            if trigger != .foreground {
                log(trigger, inBackground, .authenticationRequired, now: now)
            }
            return .authenticationRequired
        }
        guard connectivity.isOnline else {
            consecutiveSyncFailures += 1
            log(trigger, inBackground, .offline, now: now)
            return .offline
        }
        // The watch, the timer and the app can ask within seconds of each other;
        // CareLink only changes every five minutes, so answer from memory.
        // An opened glance only reuses a query from the last few seconds.
        let memoryWindow: TimeInterval = trigger == .glanceRequest ? 10 : 60
        if trigger != .manual, let reading, let lastFetch = lastCareLinkFetchAt,
           now.timeIntervalSince(lastFetch) < memoryWindow {
            // The watch keeps what it received; resend the same reading only if
            // it may not have arrived (more than 30 s ago).
            let alreadyDelivered = lastGarminDelivery.map {
                $0.reading == reading.sourceTimestamp && now.timeIntervalSince($0.at) < 30
            } ?? false
            let answersWatch = trigger.isWatchRequest && garminBridge.canSend && !alreadyDelivered
            if answersWatch { sendToGarmin() }
            if trigger != .foreground {
                log(trigger, inBackground, .unchanged,
                    readingAge: Int(now.timeIntervalSince(reading.sourceTimestamp)),
                    sent: answersWatch, detail: L10n.t("des de la memòria (<1 min)", "desde la memoria (<1 min)", "from memory (<1 min)"), now: now)
            }
            return .unchanged
        }
        let previous = reading?.sourceTimestamp
        let started = Date()
        let succeeded = await refreshFromCareLink()
        let latency = Int(Date().timeIntervalSince(started) * 1000)
        guard succeeded, let reading else {
            watchReplyPending = false
            consecutiveSyncFailures += 1
            let outcome: SyncOutcome = careLinkSession.status == .sessionExpired ? .authenticationRequired : .failed
            log(trigger, inBackground, outcome, latency: latency,
                detail: CareLinkAuthTrace.shared.latest() ?? lastError, now: now)
            return outcome
        }
        lastCareLinkFetchAt = Date()
        consecutiveSyncFailures = 0
        let connection = careLinkSession.usesConnect ? "Connect" : "Web"
        let uploadGap = careLinkMetrics?.lastMedicalDeviceUpdate.map {
            Int(reading.sourceTimestamp.timeIntervalSince($0))
        }
        let timingDetail = uploadGap.map {
            "\(connection) · " + L10n.t("lectura vs pujada", "lectura vs subida", "reading vs upload") + " \($0) s"
        } ?? connection
        // CareLink answered, but MiniMed Mobile stopped uploading: say so, it
        // is not a Glycosport disconnection (seen overnight in the sync log).
        let uploadAge = careLinkMetrics?.lastMedicalDeviceUpdate.map { Int(Date().timeIntervalSince($0) / 60) }
        let uploadDetail = uploadAge.flatMap { $0 > 15 ? $0 : nil }.map {
            timingDetail + " · " + L10n.t("MiniMed Mobile sense pujar fa \($0) min", "MiniMed Mobile sin subir hace \($0) min", "no MiniMed Mobile upload for \($0) min")
        } ?? timingDetail
        let isNew = reading.sourceTimestamp != previous
        // An explicit request from the watch or the user is always answered;
        // new readings are pushed unless the user turned that off.
        let autoSend = UserDefaults.standard.object(forKey: Self.garminAutoSendKey) as? Bool ?? true
        let shouldSend = garminBridge.canSend &&
            ((isNew && autoSend) || trigger.isWatchRequest || trigger == .manual || watchReplyPending)
        watchReplyPending = false
        if shouldSend { sendToGarmin() }
        let outcome: SyncOutcome = isNew ? .newReading : .unchanged
        log(
            trigger, inBackground, outcome,
            readingAge: Int(Date().timeIntervalSince(reading.sourceTimestamp)),
            latency: latency, sent: shouldSend, detail: uploadDetail, now: now
        )
        return outcome
    }

    #if DEBUG
    /// Simulator only: a sample reading for screenshots without CareLink.
    private func showDemoReading() {
        let now = Date()
        // Measured 6 minutes ago, as CareLink usually delivers it on iPhone.
        reading = displayed(try! GlucoseReading(
            glucose: 112, unit: .mgdl, trend: .downRight,
            sourceTimestamp: now.addingTimeInterval(-6 * 60), receivedTimestamp: now, status: .ok
        ))
    }

    /// Simulator only: a fictitious 45-minute run with one CH entry, the same
    /// one the Android debug build offers.
    private func addDemoSession() {
        let now = Date().timeIntervalSince1970
        let start = Int(now) - 55 * 60
        for minute in 0...45 {
            let heartRate = 110 + Int(Double(minute) * 1.3) + (20...30 ~= minute ? 20 : 0)
            activityLog.append(payload: [
                "ts": start + minute * 60, "start": start, "state": minute == 45 ? 3 : 1,
                "elapsed": minute * 60_000, "sport": 1, "hr": heartRate,
                "zone": heartRate > 160 ? 4 : (heartRate > 130 ? 3 : 2),
                "alt": 120.0 + Double(minute) * 2.5, "asc": Double(minute) * 2.5, "temp": 18.0
            ], glucoseReading: nil, careLinkMetrics: nil)
        }
        activityLog.recordGlucose((0...13).map {
            GlucoseSample(timestamp: Date(timeIntervalSince1970: TimeInterval(start + $0 * 300)), glucose: 158 - $0 * 4)
        })
        if let summary = activityLog.summaries.first(where: { Int($0.startedAt.timeIntervalSince1970) == start }) {
            activityLog.addIntervention(to: summary, at: summary.startedAt.addingTimeInterval(20 * 60), kind: .carbohydrates, amount: 20)
            activityLog.addIntervention(to: summary, at: summary.startedAt.addingTimeInterval(35 * 60), kind: .insulin, amount: 1.5)
        }
    }
    #endif

    /// Restores sessions from a JSON export, e.g. one made with the earlier
    /// build of the app before the bundle identifier changed.
    func importSessions(from url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        importAlertTitle = L10n.t("Importació de sessions", "Importación de sesiones", "Sessions import")
        do {
            let result = try activityLog.importExport(Data(contentsOf: url))
            fitImportMessage = L10n.t(
                "Fitxer amb \(result.sessionsInFile) sessions: \(result.newSessions) de noves i \(result.newInterventions) anotacions de CH o insulina. Les que ja hi eren no s’han tocat.",
                "Archivo con \(result.sessionsInFile) sesiones: \(result.newSessions) nuevas y \(result.newInterventions) anotaciones de CH o insulina. Las que ya estaban no se han tocado.",
                "File with \(result.sessionsInFile) sessions: \(result.newSessions) new and \(result.newInterventions) CH or insulin entries. Existing ones were left untouched."
            )
        } catch {
            fitImportMessage = L10n.t(
                "No s’ha pogut llegir el fitxer: ha de ser l’exportació «JSON complet» de Glycosport.",
                "No se ha podido leer el archivo: debe ser la exportación «JSON completo» de Glycosport.",
                "The file could not be read: it must be a Glycosport “full JSON” export."
            )
        }
    }

    /// Imports beat-to-beat HRV from a Garmin FIT (or zipped FIT) file.
    func importFIT(from url: URL) {
        importAlertTitle = L10n.t("Importació FIT", "Importación FIT", "FIT import")
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let time: (Date) -> String = { $0.formatted(.app(date: .abbreviated, time: .shortened)) }
        do {
            let activity = try FitFile.activity(from: Data(contentsOf: url))
            switch activityLog.importHRV(from: activity) {
            case let .imported(start, values):
                let format: (Double?) -> String = { $0.map { String(format: "%.0f ms", $0) } ?? "—" }
                fitImportMessage = L10n.t(
                    "HRV importada a la sessió de \(time(start)): inici \(format(values.initial)), final \(format(values.final)), mitjana \(format(values.average)) · \(values.beats) batecs.",
                    "HRV importada en la sesión de \(time(start)): inicio \(format(values.initial)), final \(format(values.final)), media \(format(values.average)) · \(values.beats) latidos.",
                    "HRV imported into the \(time(start)) session: start \(format(values.initial)), end \(format(values.final)), average \(format(values.average)) · \(values.beats) beats."
                )
            case let .noMatchingSession(start):
                let when = start.map(time) ?? "—"
                fitImportMessage = L10n.t(
                    "Cap sessió de Glycosport comença a \(when) (±3 min). El fitxer ha de ser de la mateixa activitat que va registrar el Data Field.",
                    "Ninguna sesión de Glycosport empieza a las \(when) (±3 min). El archivo debe ser de la misma actividad que registró el Data Field.",
                    "No Glycosport session starts at \(when) (±3 min). The file must be from the same activity the Data Field recorded."
                )
            case let .noBeatToBeatData(beats):
                fitImportMessage = L10n.t(
                    "El fitxer no conté prou intervals entre batecs (\(beats)). Cal activar el registre d’HRV al rellotge; sovint només funciona amb una banda de pit.",
                    "El archivo no contiene suficientes intervalos entre latidos (\(beats)). Hay que activar el registro de HRV en el reloj; a menudo solo funciona con una banda de pecho.",
                    "The file does not contain enough beat-to-beat intervals (\(beats)). Enable HRV logging on the watch; it often requires a chest strap."
                )
            }
        } catch {
            fitImportMessage = L10n.t(
                "No s’ha pogut llegir el fitxer: ha de ser un FIT d’activitat de Garmin o un .zip que en contingui un.",
                "No se ha podido leer el archivo: debe ser un FIT de actividad de Garmin o un .zip que lo contenga.",
                "The file could not be read: it must be a Garmin activity FIT file or a .zip containing one."
            )
        }
    }

    /// Applies the unit chosen in Ajustos ("auto" keeps CareLink's).
    private func displayed(_ reading: GlucoseReading) -> GlucoseReading {
        switch UserDefaults.standard.string(forKey: Self.displayUnitKey) {
        case "mgdl": reading.withUnit(.mgdl)
        case "mmol": reading.withUnit(.mmol)
        default: reading
        }
    }

    func applyDisplayUnit() {
        guard let reading else { return }
        let choice = UserDefaults.standard.string(forKey: Self.displayUnitKey) ?? "auto"
        if choice == "auto" {
            Task { await refreshFromCareLink() }
        } else {
            self.reading = displayed(reading)
        }
    }

    /// Delay before the next automatic update while the app is on screen.
    func nextSyncDelay(now: Date = Date()) -> TimeInterval {
        SyncSchedule.nextDelay(
            lastUpload: careLinkMetrics?.lastMedicalDeviceUpdate ?? reading?.sourceTimestamp,
            now: now,
            consecutiveFailures: consecutiveSyncFailures
        )
    }

    private func log(
        _ trigger: SyncTrigger,
        _ inBackground: Bool,
        _ outcome: SyncOutcome,
        readingAge: Int? = nil,
        latency: Int? = nil,
        sent: Bool = false,
        detail: String? = nil,
        now: Date
    ) {
        syncLog.append(SyncEvent(
            date: now, trigger: trigger, inBackground: inBackground, outcome: outcome,
            readingAgeSeconds: readingAge, latencyMilliseconds: latency, sentToGarmin: sent,
            detail: detail
        ))
    }

    func reconcileSessionsFromCareLinkIfNeeded(now: Date = Date(), force: Bool = false) async {
        guard careLinkSession.status == .connected,
              careLinkSession.supportsDashboardHistory,
              activityLog.needsGlucoseReconciliation(now: now),
              force || (lastSessionReconciliationAt.map({ now.timeIntervalSince($0) >= 5 * 60 }) ?? true) else {
            return
        }
        lastSessionReconciliationAt = now
        let oldest = now.addingTimeInterval(-30 * 24 * 60 * 60)
        let missing = activityLog.summaries.filter {
            $0.startedAt >= oldest && activityLog.glucoseDuring($0).isEmpty
        }
        guard let start = missing.map(\.startedAt).min(),
              let end = missing.map({ activityLog.endDate(for: $0).addingTimeInterval(60 * 60) }).max() else {
            return
        }
        await reconcileCareLinkHistory(from: start, to: min(end, now))
    }

    func reconcileSessionFromCareLink(_ summary: ActivitySummary, now: Date = Date()) async {
        let sessionEnd = activityLog.endDate(for: summary)
        let locallyAvailable = activityLog.glucoseDuring(summary)
        if !locallyAvailable.isEmpty {
            careLinkHistoryCount = locallyAvailable.count
            careLinkHistoryRange = locallyAvailable.first.flatMap { first in
                locallyAvailable.last.map { first.timestamp...$0.timestamp }
            }
            careLinkHistoryMessage = L10n.t(
                "La glucosa d’aquesta sessió ja estava desada localment.",
                "La glucosa de esta sesión ya estaba guardada localmente.",
                "Glucose for this session was already saved locally."
            )
            return
        }
        guard careLinkSession.status == .connected else {
            lastError = L10n.t(
                "Connecta CareLink abans de recuperar aquesta sessió.",
                "Conecta CareLink antes de recuperar esta sesión.",
                "Connect CareLink before recovering this session."
            )
            return
        }
        let end = min(sessionEnd.addingTimeInterval(60 * 60), now)
        await reconcileCareLinkHistory(from: summary.startedAt, to: end)
    }

    /// Downloads CareLink's complete rolling dashboard window in the
    /// background. Six-hour throttling survives app restarts; session-linked
    /// samples are retained locally after they leave CareLink's 30-day window.
    func syncThirtyDayCareLinkHistoryIfNeeded(now: Date = Date(), force: Bool = false) async {
        guard careLinkSession.status == .connected,
              careLinkSession.supportsDashboardHistory else { return }
        let defaults = UserDefaults.standard
        let lastSync = defaults.object(forKey: fullHistorySyncKey) as? Date
        guard force || lastSync.map({ now.timeIntervalSince($0) >= 6 * 60 * 60 }) ?? true else { return }
        // The attempt counts even when it fails: a broken history endpoint must not be called again
        // on every 5-minute refresh. This background copy only stores; it shows no message, so it
        // never puts a history error over a live reading that is fine.
        defaults.set(now, forKey: fullHistorySyncKey)
        if let history = try? await careLinkSession.glucoseHistory(from: now.addingTimeInterval(-30 * 24 * 60 * 60), to: now) {
            activityLog.recordGlucose(history)
        }
    }

    @discardableResult
    private func reconcileCareLinkHistory(from start: Date, to end: Date) async -> Bool {
        guard !careLinkHistoryIsLoading, start < end else { return false }
        careLinkHistoryIsLoading = true
        careLinkHistoryRequestedRange = start...end
        careLinkHistoryRange = nil
        careLinkHistoryCount = 0
        careLinkHistoryMessage = L10n.t(
            "Recuperant l’historial de CareLink…",
            "Recuperando el historial de CareLink…",
            "Recovering CareLink history…"
        )
        lastError = nil
        defer { careLinkHistoryIsLoading = false }
        do {
            let fetchedHistory = try await careLinkSession.glucoseHistory(from: start, to: end)
            // Persist the complete CareLink window so one network request can
            // hydrate multiple Garmin sessions. Session views always select
            // their own interval from this local store.
            activityLog.recordGlucose(fetchedHistory)
            let requestedHistory = fetchedHistory.filter {
                $0.timestamp >= start && $0.timestamp <= end
            }
            careLinkHistoryCount = requestedHistory.count
            careLinkHistoryRange = fetchedHistory.first.flatMap { first in
                fetchedHistory.last.map { first.timestamp...$0.timestamp }
            }
            if requestedHistory.isEmpty {
                careLinkHistoryMessage = L10n.t(
                    "CareLink no ha retornat glucosa per al període exacte de la sessió.",
                    "CareLink no ha devuelto glucosa para el periodo exacto de la sesión.",
                    "CareLink returned no glucose for the session's exact period."
                )
                lastError = careLinkHistoryMessage
            } else {
                careLinkHistoryMessage = L10n.t(
                    "S’han associat \(requestedHistory.count) lectures a la sessió i s’ha desat tot el període disponible.",
                    "Se han asociado \(requestedHistory.count) lecturas a la sesión y se ha guardado todo el periodo disponible.",
                    "Associated \(requestedHistory.count) readings with the session and saved the complete available period."
                )
            }
            return true
        } catch CareLinkAPIError.authenticationRequired {
            careLinkHistoryMessage = L10n.t(
                "La sessió de CareLink ha caducat. Torna-la a connectar.",
                "La sesión de CareLink ha caducado. Vuelve a conectarla.",
                "The CareLink session has expired. Connect it again."
            )
            lastError = careLinkHistoryMessage
            return false
        } catch CareLinkAPIError.http(let status) {
            careLinkHistoryMessage = L10n.t(
                "CareLink ha retornat un error HTTP en recuperar l’historial",
                "CareLink ha devuelto un error HTTP al recuperar el historial",
                "CareLink returned an HTTP error while recovering history"
            ) + " \(status)."
            lastError = careLinkHistoryMessage
            return false
        } catch CareLinkAPIError.historyRequiresPatientSession {
            careLinkHistoryMessage = L10n.t(
                "L’historial de 30 dies necessita també la sessió web de pacient de CareLink. CareLink Connect només dona les darreres 24 h.",
                "El historial de 30 días necesita también la sesión web de paciente de CareLink. CareLink Connect solo ofrece las últimas 24 h.",
                "The 30-day history also needs the CareLink patient web session. CareLink Connect only provides the last 24 h."
            )
            lastError = careLinkHistoryMessage
            return false
        } catch CareLinkAPIError.invalidHistory(let diagnostic) {
            careLinkHistoryMessage = L10n.t(
                "CareLink ha respost sense historial interpretable",
                "CareLink ha respondido sin historial interpretable",
                "CareLink returned no readable history"
            ) + ". \(diagnostic)"
            lastError = careLinkHistoryMessage
            return false
        } catch {
            careLinkHistoryMessage = L10n.t(
                "No s’ha pogut recuperar l’historial de CareLink.",
                "No se ha podido recuperar el historial de CareLink.",
                "CareLink history could not be recovered."
            )
            lastError = careLinkHistoryMessage
            return false
        }
    }

}

/// Asks iOS for the short extension apps get to finish work after being
/// woken in the background, and gives it back as soon as the sync ends.
@MainActor
private final class BackgroundTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init(active: Bool) {
        guard active else { return }
        identifier = UIApplication.shared.beginBackgroundTask(withName: "CareLinkSync") { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
