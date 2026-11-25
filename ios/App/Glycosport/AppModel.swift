import Foundation
import Combine
import UIKit
import UserNotifications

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
    /// Outcome of the last sessions import, shown as an alert.
    @Published var importMessage: String?

    let garminBridge = GarminBridge()
    let careLinkSession = CareLinkSession()
    let libreLinkUp = LibreLinkUpSource()
    let dexcomShare = DexcomShareSource()
    /// The source the sync reads from, chosen in Settings; each one keeps its own screens.
    @Published var sourceKind = SourceKind.selected {
        didSet { UserDefaults.standard.set(sourceKind.rawValue, forKey: SourceKind.key) }
    }
    private var source: any GlucoseSource {
        switch sourceKind {
        case .careLink: careLinkSession
        case .libreLinkUp: libreLinkUp
        case .dexcomShare: dexcomShare
        }
    }
    var sourceStatus: ConnectionStatus { source.status }
    let activityLog = ActivityLog()
    let syncLog = SyncLog()
    let connectivity = ConnectivityMonitor()
    let health = HealthExport()
    private var consecutiveSyncFailures = 0
    /// CareLink timeouts in a row; two mean the network, not CareLink, is the likely cause.
    private var consecutiveTimeouts = 0
    private var lastCareLinkFetchAt: Date?
    /// Last reading handed to the watch, to avoid resending an identical one.
    private var lastGarminDelivery: (reading: Date, at: Date)?
    private var lastGarminRefreshRequestAt: Date?
    /// A watch request arrived while CareLink was already being queried:
    /// answer it with that query's result instead of dropping it.
    private var watchReplyPending = false
    private var lastSessionReconciliationAt: Date?
    /// When CareLink last showed the pump's clock ahead of the iPhone's, and by how much.
    private var pumpClockAhead: (minutes: Int, at: Date)?
    /// The session the watch is recording: its start and when its latest sample arrived.
    private var recordingSession: (start: Int, at: Date)?
    private var pumpClockNotifiedSession: Int?
    private var askedForNotifications = false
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
        Publishers.Merge3(health.objectWillChange, libreLinkUp.objectWillChange, dexcomShare.objectWillChange)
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
            if let start = (payload["start"] as? NSNumber)?.intValue {
                self.recordingSession = (start, Date())
                self.notifyPumpClockIfRecording()
            }
        }
        garminBridge.onSendResult = { [weak self] result in
            self?.log(.garminRequest, UIApplication.shared.applicationState == .background, .note,
                      detail: "Garmin · " + result, now: Date())
        }
        garminBridge.onIntervention = { [weak self] payload in
            guard let self else { return }
            let before = self.activityLog.interventions.count
            self.activityLog.addGarminIntervention(payload: payload)
            // Diagnostic: every CH/insulin entry from the watch is visible in the sync log.
            let stored = self.activityLog.interventions.count > before
            self.log(.garminRequest, UIApplication.shared.applicationState == .background, .note,
                     detail: L10n.t("Anotació del rellotge", "Anotación del reloj", "Watch entry") + ": "
                        + "\(payload["kind"] ?? "?") \(payload["amount"] ?? "?") · "
                        + (stored ? L10n.t("desada", "guardada", "saved") : L10n.t("descartada", "descartada", "discarded")),
                     now: Date())
        }
        Task {
            await source.restore()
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
        // One session per sport with its own header photo: cycling, swimming, walking, yoga, strength.
        if ProcessInfo.processInfo.arguments.contains("-demoSports") {
            for (index, sport) in [(2, nil), (5, nil), (11, nil), (10, 19), (10, 20)].enumerated() {
                addDemoSession(sport: sport.0, subSport: sport.1, hoursAgo: index + 1)
            }
        }
        // A full JSON export placed in Documents (the web page's demo ride and 24 h of glucose).
        if ProcessInfo.processInfo.arguments.contains("-demoImport"),
           let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
           let data = try? Data(contentsOf: docs.appendingPathComponent("glycosport-demo.json")) {
            _ = try? activityLog.importExport(data)
        }
        #endif
    }

    /// True when a watch app that is open got the reading.
    @discardableResult
    func sendToGarmin() -> Bool {
        guard let reading else {
            lastError = L10n.t("Encara no hi ha cap lectura.", "Todavía no hay ninguna lectura.", "There is no reading yet.")
            return false
        }
        let sent = garminBridge.send(reading, history: readingHistory, metrics: careLinkMetrics)
        if sent { lastGarminDelivery = (reading.sourceTimestamp, Date()) }
        return sent
    }

    #if DEBUG
    static let demoConnected = ProcessInfo.processInfo.arguments.contains("-demoConnected")
    #endif

    nonisolated static func pumpClockMessage(minutesAhead minutes: Int) -> String {
        let lead = minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes) min"
        return L10n.t(
            "L’hora de la bomba va \(lead) avançada respecte a la de l’iPhone. Mentre no coincideixin, Glycosport no mostra ni desa lectures de CareLink.",
            "La hora de la bomba va \(lead) adelantada respecto a la del iPhone. Mientras no coincidan, Glycosport no muestra ni guarda lecturas de CareLink.",
            "The pump’s clock is \(lead) ahead of the iPhone’s. While they differ, Glycosport neither shows nor stores CareLink readings.")
    }

    /// Once per session, and only while both facts are fresh: CareLink showed the pump's clock
    /// ahead in the last 10 minutes and the watch sent a sample of that session in the last 10.
    nonisolated static func pumpClockNoticeIsDue(
        detectedAt: Date?, session: (start: Int, at: Date)?, notifiedSession: Int?, now: Date
    ) -> Bool {
        guard let detectedAt, let session, session.start != notifiedSession else { return false }
        return now.timeIntervalSince(detectedAt) < 10 * 60 && now.timeIntervalSince(session.at) < 10 * 60
    }

    /// Tells the user, on the iPhone (and on the watch if Garmin Connect mirrors notifications),
    /// that the session being recorded is getting no glucose because the clocks differ.
    private func notifyPumpClockIfRecording() {
        guard let ahead = pumpClockAhead, Self.pumpClockNoticeIsDue(
            detectedAt: ahead.at, session: recordingSession, notifiedSession: pumpClockNotifiedSession, now: Date()
        ) else { return }
        pumpClockNotifiedSession = recordingSession?.start
        let content = UNMutableNotificationContent()
        content.title = L10n.t(
            "L’hora de la bomba i la de l’iPhone no coincideixen",
            "La hora de la bomba y la del iPhone no coinciden",
            "The pump’s clock and the iPhone’s differ")
        content.body = Self.pumpClockMessage(minutesAhead: ahead.minutes)
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "glycosport.pump-clock", content: content, trigger: nil)
        )
    }

    @discardableResult
    func refreshFromCareLink() async -> Bool {
        #if DEBUG
        if Self.demoConnected { return true }   // no CareLink account in the simulator
        #endif
        guard !careLinkIsLoading else { return false }
        careLinkIsLoading = true
        lastError = nil
        defer { careLinkIsLoading = false }
        // The only notification is the pump clock warning, so only CareLink users are asked, once,
        // with the app on screen (iOS shows no permission question in the background).
        if sourceKind == .careLink, source.status == .connected, !askedForNotifications,
           UIApplication.shared.applicationState == .active {
            askedForNotifications = true
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        do {
            let snapshot = try await source.latestSnapshot()
            consecutiveTimeouts = 0
            pumpClockAhead = nil
            reading = displayed(snapshot.reading)
            readingHistory = snapshot.history
            careLinkHistoryCount = snapshot.history.count
            careLinkHistoryRange = snapshot.history.first.flatMap { first in
                snapshot.history.last.map { first.timestamp...$0.timestamp }
            }
            activityLog.recordGlucose(snapshot.history, current: snapshot.reading)
            careLinkMetrics = snapshot.metrics
            sourceName = sourceKind.title
            lastError = nil
            // Only real CareLink readings reach Apple Health, never sample data.
            let current = GlucoseSample(timestamp: snapshot.reading.sourceTimestamp, glucose: snapshot.reading.glucose)
            Task { [weak self] in
                await self?.health.export(glucose: snapshot.history + [current])
            }
            return true
        } catch GlucoseSourceError.authenticationRequired {
            lastError = L10n.t("La sessió de CareLink ha caducat. Torna-la a connectar.", "La sesión de CareLink ha caducado. Vuelve a conectarla.", "The CareLink session has expired. Connect it again.")
        } catch GlucoseSourceError.http(let status) {
            lastError = L10n.t("CareLink ha retornat un error HTTP", "CareLink ha devuelto un error HTTP", "CareLink returned HTTP error") + " \(status)."
        } catch let error as URLError {
            // Night-time failures in the log were 20 s timeouts, not bad data.
            consecutiveTimeouts = error.code == .timedOut ? consecutiveTimeouts + 1 : 0
            lastError = consecutiveTimeouts >= 2
                // The phone says it is online, yet nothing comes back: weak signal or a network without Internet.
                ? L10n.t("CareLink no respon: potser hi ha poca cobertura o el wifi no dona accés a Internet. Es tornarà a provar.",
                         "CareLink no responde: quizá hay poca cobertura o el wifi no da acceso a Internet. Se volverá a intentar.",
                         "CareLink is not answering: the signal may be weak or the Wi-Fi may have no Internet access. It will retry.")
                : error.code == .timedOut
                ? L10n.t("CareLink no ha respost en 20 s; es tornarà a provar.", "CareLink no ha respondido en 20 s; se volverá a intentar.", "CareLink did not answer within 20 s; it will retry.")
                : L10n.t("No s’ha pogut arribar a CareLink", "No se ha podido llegar a CareLink", "CareLink could not be reached") + " (URLError \(error.code.rawValue))."
        } catch GlucoseSourceError.noSensorReading {
            lastError = L10n.t(
                "CareLink no té cap lectura recent del sensor. Passa en canviar el sensor, mentre s’escalfa o si la bomba s’ha desconnectat de MiniMed Mobile; torna quan el sensor dona lectures.",
                "CareLink no tiene ninguna lectura reciente del sensor. Pasa al cambiar el sensor, mientras se calienta o si la bomba se ha desconectado de MiniMed Mobile; vuelve cuando el sensor da lecturas.",
                "CareLink has no recent sensor reading. This happens during a sensor change or warm-up, or if the pump has disconnected from MiniMed Mobile; it comes back once the sensor reads again.")
        } catch GlucoseSourceError.pumpClockAhead(let minutes) {
            lastError = Self.pumpClockMessage(minutesAhead: minutes)
            pumpClockAhead = (minutes, Date())
            notifyPumpClockIfRecording()
        } catch GlucoseSourceError.invalidReading(let diagnostic) {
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
        let status = source.status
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
            let answersWatch = trigger.isWatchRequest && garminBridge.canSend && !alreadyDelivered && sendToGarmin()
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
            let outcome: SyncOutcome = source.status == .sessionExpired ? .authenticationRequired : .failed
            log(trigger, inBackground, outcome, latency: latency,
                detail: (CareLinkAuthTrace.shared.latest() ?? lastError ?? "")
                    + " · " + L10n.t("xarxa", "red", "network") + ": " + connectivity.network, now: now)
            return outcome
        }
        lastCareLinkFetchAt = Date()
        consecutiveSyncFailures = 0
        let uploadGap = careLinkMetrics?.lastMedicalDeviceUpdate.map {
            Int(reading.sourceTimestamp.timeIntervalSince($0))
        }
        let timingDetail = uploadGap.map {
            "Connect · " + L10n.t("lectura vs pujada", "lectura vs subida", "reading vs upload") + " \($0) s"
        } ?? "Connect"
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
        let sent = shouldSend && sendToGarmin()
        let outcome: SyncOutcome = isNew ? .newReading : .unchanged
        log(
            trigger, inBackground, outcome,
            readingAge: Int(Date().timeIntervalSince(reading.sourceTimestamp)),
            latency: latency, sent: sent, detail: uploadDetail, now: now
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
    /// one the Android debug build offers. Other sports test the session headers.
    private func addDemoSession(sport: Int = 1, subSport: Int? = nil, hoursAgo: Int = 0) {
        let now = Date().timeIntervalSince1970
        let start = Int(now) - 55 * 60 - hoursAgo * 3600
        for minute in 0...45 {
            let heartRate = 110 + Int(Double(minute) * 1.3) + (20...30 ~= minute ? 20 : 0)
            activityLog.append(payload: [
                "ts": start + minute * 60, "start": start, "state": minute == 45 ? 3 : 1,
                "elapsed": minute * 60_000, "sport": sport, "sub": subSport as Any, "hr": heartRate,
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
        do {
            let result = try activityLog.importExport(Data(contentsOf: url))
            importMessage = L10n.t(
                "Fitxer amb \(result.sessionsInFile) sessions: \(result.newSessions) de noves i \(result.newInterventions) anotacions de CH o insulina. Les que ja hi eren no s’han tocat.",
                "Archivo con \(result.sessionsInFile) sesiones: \(result.newSessions) nuevas y \(result.newInterventions) anotaciones de CH o insulina. Las que ya estaban no se han tocado.",
                "File with \(result.sessionsInFile) sessions: \(result.newSessions) new and \(result.newInterventions) CH or insulin entries. Existing ones were left untouched."
            )
        } catch {
            importMessage = L10n.t(
                "No s’ha pogut llegir el fitxer: ha de ser l’exportació «JSON complet» de Glycosport.",
                "No se ha podido leer el archivo: debe ser la exportación «JSON completo» de Glycosport.",
                "The file could not be read: it must be a Glycosport “full JSON” export."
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
        guard source.status == .connected,
              activityLog.needsGlucoseReconciliation(now: now),
              force || (lastSessionReconciliationAt.map({ now.timeIntervalSince($0) >= 5 * 60 }) ?? true) else {
            return
        }
        lastSessionReconciliationAt = now
        let oldest = now.addingTimeInterval(-Self.careLinkWindow)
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
        // CareLink Connect only keeps 24 h: older glucose comes from the Garmin FIT file instead.
        guard isWithinCareLinkWindow(summary, now: now) else {
            careLinkHistoryMessage = Self.outsideCareLinkWindow
            lastError = careLinkHistoryMessage
            return
        }
        guard source.status == .connected else {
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

    /// How far back CareLink Connect returns glucose.
    private static let careLinkWindow: TimeInterval = 24 * 60 * 60
    private static let useMCP = L10n.t(
        "Pots recuperar-la amb l’MCP de Glycosport, que la llegeix del fitxer FIT de Garmin.",
        "Puedes recuperarla con el MCP de Glycosport, que la lee del archivo FIT de Garmin.",
        "You can recover it with the Glycosport MCP, which reads it from the Garmin FIT file.")
    static var outsideCareLinkWindow: String {
        L10n.t(
            "Aquesta sessió no té glucosa i ja no és a les darreres 24 h de CareLink.",
            "Esta sesión no tiene glucosa y ya no está en las últimas 24 h de CareLink.",
            "This session has no glucose and is no longer within CareLink's last 24 h.") + " " + useMCP
    }

    func isWithinCareLinkWindow(_ summary: ActivitySummary, now: Date = Date()) -> Bool {
        summary.startedAt >= now.addingTimeInterval(-Self.careLinkWindow)
    }

    private func reconcileCareLinkHistory(from start: Date, to end: Date) async {
        guard !careLinkHistoryIsLoading, start < end else { return }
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
            let fetchedHistory = try await source.glucoseHistory(from: start, to: end)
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
                ) + " " + Self.useMCP
                lastError = careLinkHistoryMessage
            } else {
                careLinkHistoryMessage = L10n.t(
                    "S’han associat \(requestedHistory.count) lectures a la sessió i s’ha desat tot el període disponible.",
                    "Se han asociado \(requestedHistory.count) lecturas a la sesión y se ha guardado todo el periodo disponible.",
                    "Associated \(requestedHistory.count) readings with the session and saved the complete available period."
                )
            }
        } catch GlucoseSourceError.authenticationRequired {
            careLinkHistoryMessage = L10n.t(
                "La sessió de CareLink ha caducat. Torna-la a connectar.",
                "La sesión de CareLink ha caducado. Vuelve a conectarla.",
                "The CareLink session has expired. Connect it again."
            )
            lastError = careLinkHistoryMessage
        } catch GlucoseSourceError.http(let status) {
            careLinkHistoryMessage = L10n.t(
                "CareLink ha retornat un error HTTP en recuperar l’historial",
                "CareLink ha devuelto un error HTTP al recuperar el historial",
                "CareLink returned an HTTP error while recovering history"
            ) + " \(status)."
            lastError = careLinkHistoryMessage
        } catch {
            careLinkHistoryMessage = L10n.t(
                "No s’ha pogut recuperar l’historial de CareLink.",
                "No se ha podido recuperar el historial de CareLink.",
                "CareLink history could not be recovered."
            )
            lastError = careLinkHistoryMessage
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
