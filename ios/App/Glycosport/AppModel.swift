import Foundation
import Combine

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var reading: GlucoseReading?
    @Published private(set) var readingHistory: [GlucoseSample] = []
    @Published private(set) var careLinkMetrics: CareLinkMetrics?
    @Published private(set) var careLinkFieldPaths: [String] = []
    @Published private(set) var careLinkSensorDiagnostics: [String] = []
    @Published private(set) var careLinkHistoryRange: ClosedRange<Date>?
    @Published private(set) var careLinkHistoryRequestedRange: ClosedRange<Date>?
    @Published private(set) var careLinkHistoryCount = 0
    @Published private(set) var sourceName = L10n.t("Dades fictícies", "Datos ficticios", "Sample data")
    @Published private(set) var lastError: String?
    @Published private(set) var careLinkIsLoading = false
    @Published private(set) var careLinkHistoryIsLoading = false
    @Published private(set) var careLinkHistoryMessage: String?

    let garminBridge = GarminBridge()
    let careLinkSession = CareLinkSession()
    let activityLog = ActivityLog()
    private let source: any ReadingSource
    private var lastGarminRefreshRequestAt: Date?
    private var lastSessionReconciliationAt: Date?
    private let fullHistorySyncKey = "carelink.full-history-sync.v1"
    private var cancellables = Set<AnyCancellable>()

    init(source: any ReadingSource = MockReadingSource()) {
        self.source = source
        Publishers.Merge3(
            activityLog.objectWillChange,
            careLinkSession.objectWillChange,
            garminBridge.objectWillChange
        )
        .sink { [weak self] _ in self?.objectWillChange.send() }
        .store(in: &cancellables)
        garminBridge.onRefreshRequested = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let now = Date()
                // Updating a Connect IQ app can activate it again and emit another
                // refresh command. Ignore that echo so it cannot create a send loop.
                guard self.garminBridge.status != .sending,
                      self.lastGarminRefreshRequestAt.map({ now.timeIntervalSince($0) > 5 }) ?? true else { return }
                self.lastGarminRefreshRequestAt = now
                await self.refreshCareLinkAndSend()
            }
        }
        garminBridge.onActivitySample = { [weak self] payload in
            guard let self else { return }
            self.activityLog.append(payload: payload, glucoseReading: self.reading, careLinkMetrics: self.careLinkMetrics)
        }
        garminBridge.onIntervention = { [weak self] payload in
            self?.activityLog.addGarminIntervention(payload: payload)
        }
        Task { await careLinkSession.restore() }
    }

    func refresh() async {
        do {
            reading = try await source.latestReading()
            sourceName = source.displayName
            lastError = nil
        } catch {
            lastError = L10n.t("No s'ha pogut obtenir la lectura de prova.", "No se ha podido obtener la lectura de prueba.", "The sample reading could not be generated.")
        }
    }

    func sendToGarmin() {
        guard let reading else {
            lastError = L10n.t("Primer cal generar una lectura de prova.", "Primero hay que generar una lectura de prueba.", "Generate a sample reading first.")
            return
        }
        garminBridge.send(reading, history: readingHistory, metrics: careLinkMetrics)
    }

    @discardableResult
    func refreshFromCareLink() async -> Bool {
        guard !careLinkIsLoading else { return false }
        careLinkIsLoading = true
        lastError = nil
        defer { careLinkIsLoading = false }
        do {
            let snapshot = try await careLinkSession.latestSnapshot()
            reading = snapshot.reading
            readingHistory = snapshot.history
            careLinkHistoryCount = snapshot.history.count
            careLinkHistoryRange = snapshot.history.first.flatMap { first in
                snapshot.history.last.map { first.timestamp...$0.timestamp }
            }
            activityLog.recordGlucose(snapshot.history, current: snapshot.reading)
            careLinkMetrics = snapshot.metrics
            careLinkFieldPaths = snapshot.availableFieldPaths
            careLinkSensorDiagnostics = snapshot.sensorDiagnostics
            sourceName = "CareLink"
            lastError = nil
            Task { [weak self] in
                await self?.syncThirtyDayCareLinkHistoryIfNeeded()
            }
            return true
        } catch CareLinkAPIError.authenticationRequired {
            lastError = L10n.t("La sessió de CareLink ha caducat. Torna-la a connectar.", "La sesión de CareLink ha caducado. Vuelve a conectarla.", "The CareLink session has expired. Connect it again.")
        } catch CareLinkAPIError.http(let status) {
            lastError = L10n.t("CareLink ha retornat un error HTTP", "CareLink ha devuelto un error HTTP", "CareLink returned HTTP error") + " \(status)."
        } catch CareLinkAPIError.invalidReading(let diagnostic) {
            lastError = L10n.t("CareLink no ha retornat una lectura interpretable.", "CareLink no ha devuelto una lectura interpretable.", "CareLink did not return a readable value.") + " \(diagnostic)"
        } catch {
            lastError = L10n.t("CareLink no ha retornat una lectura de glucosa vàlida.", "CareLink no ha devuelto una lectura de glucosa válida.", "CareLink did not return a valid glucose reading.")
        }
        return false
    }

    func refreshCareLinkAndSend() async {
        if await refreshFromCareLink() {
            sendToGarmin()
        }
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
        let succeeded = await reconcileCareLinkHistory(
            from: now.addingTimeInterval(-30 * 24 * 60 * 60),
            to: now
        )
        if succeeded { defaults.set(now, forKey: fullHistorySyncKey) }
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
