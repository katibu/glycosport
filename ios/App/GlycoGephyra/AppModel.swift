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
    @Published private(set) var careLinkHistoryCount = 0
    @Published private(set) var sourceName = L10n.t("Dades fictícies", "Datos ficticios", "Sample data")
    @Published private(set) var lastError: String?
    @Published private(set) var careLinkIsLoading = false

    let garminBridge = GarminBridge()
    let careLinkSession = CareLinkSession()
    let activityLog = ActivityLog()
    private let source: any ReadingSource
    private var lastGarminRefreshRequestAt: Date?
    private var lastSessionReconciliationAt: Date?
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
              activityLog.needsGlucoseReconciliation(now: now),
              force || (lastSessionReconciliationAt.map({ now.timeIntervalSince($0) >= 5 * 60 }) ?? true) else {
            return
        }
        lastSessionReconciliationAt = now
        _ = await refreshFromCareLink()
    }

}
