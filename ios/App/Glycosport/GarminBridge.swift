import ConnectIQ
import Foundation
import UIKit

@MainActor
final class GarminBridge: NSObject, ObservableObject {
    enum Status: Equatable {
        case notSelected, disconnected, connecting, ready, sending, queued, sent

        var description: String {
            switch self {
            case .notSelected: L10n.t("Sense dispositiu", "Sin dispositivo", "No device")
            case .disconnected: L10n.t("Desconnectat", "Desconectado", "Disconnected")
            case .connecting: L10n.t("Connectant", "Conectando", "Connecting")
            case .ready: L10n.t("Preparat", "Preparado", "Ready")
            case .sending: L10n.t("Enviant", "Enviando", "Sending")
            case .queued: L10n.t("Lliurat a Garmin Connect", "Entregado a Garmin Connect", "Delivered to Garmin Connect")
            case .sent: L10n.t("Enviat", "Enviado", "Sent")
            }
        }
    }

    @Published private(set) var status: Status = .notSelected
    @Published private(set) var deviceName: String?
    @Published private(set) var lastError: String?
    @Published private(set) var lastSentAt: Date?
    @Published private(set) var autoSyncEnabled: Bool
    @Published private(set) var autoSyncInterval: Int
    var onRefreshRequested: ((String?) -> Void)?
    var onActivitySample: (([String: Any]) -> Void)?
    var onIntervention: (([String: Any]) -> Void)?
    /// Diagnostic line for the sync log: what Garmin answered for each app, or that it did not answer.
    var onSendResult: ((String) -> Void)?

    /// Garmin Connect can queue a Connect IQ message even while device
    /// discovery is still reporting `.connecting`. Requiring `.ready` made the
    /// manual send button remain disabled after restoring a paired watch.
    var canSend: Bool { device != nil && status != .sending }
    #if DEBUG
    /// Simulator screenshots only.
    func demoConnect(device name: String) { deviceName = name; status = .sent; lastSentAt = Date() }
    #endif
    var displayDeviceName: String { deviceName?.isEmpty == false ? deviceName! : "Garmin" }

    private lazy var sdk = ConnectIQ.sharedInstance()
    private let dataFieldUUID = UUID(uuidString: "3e74eb5a-e908-43ac-a501-6ffbe9d2eeb1")!
    private let glanceUUID = UUID(uuidString: "db5bfba7-6181-4712-8390-173d06dc5aec")!
    private var device: IQDevice?
    private var apps: [IQApp] = []
    private var glanceApp: IQApp?
    private var isInitialized = false
    private var sendAttemptID: UUID?
    private var pendingSendCompletions = 0
    private var successfulSendCompletions = 0
    private var failedSendResultCode: Int?
    private var pendingReading: GlucoseReading?
    private var pendingHistory: [GlucoseSample] = []
    private var pendingMetrics: CareLinkMetrics?
    private var retryCount = 0
    private var lastAttemptID: UUID?
    private var unanswered: Set<String> = []
    private var attemptAnswered = false
    /// Sends in a row where Garmin received nothing; after a long time in the background
    /// the SDK can stop delivering phone → watch while watch → phone keeps working.
    private var sendsWithoutDelivery = 0
    /// A message to a watch app that is not open waits on the watch, and once that store is full the
    /// watch accepts nothing more from the phone (seen 20 and 21 Oct). So an app only gets messages
    /// while it is open and asking: the Data Field during an activity (every 2 min), the glance or
    /// the app on screen. The glance's background refresh only wakes this app; it is not answered.
    private var dataFieldAskedAt: Date?
    private var glanceAskedAt: Date?
    private func isListening(_ app: IQApp) -> Bool {
        let (askedAt, window): (Date?, TimeInterval) = app.uuid == glanceUUID ? (glanceAskedAt, 60) : (dataFieldAskedAt, 180)
        return askedAt.map { Date().timeIntervalSince($0) < window } ?? false
    }

    override init() {
        autoSyncEnabled = UserDefaults.standard.bool(forKey: "garmin.autoSync.enabled")
        let savedInterval = UserDefaults.standard.integer(forKey: "garmin.autoSync.interval")
        autoSyncInterval = [5, 10, 15, 30].contains(savedInterval) ? savedInterval : 5
        super.init()
        initializeIfNeeded()
        restoreDeviceIfAvailable()
    }

    func selectDevice() {
        initializeIfNeeded()
        sdk?.showDeviceSelection()
    }

    func handleDeviceSelection(url: URL) {
        initializeIfNeeded()
        guard let devices = sdk?.parseDeviceSelectionResponse(from: url) as? [IQDevice],
              let selected = devices.first else {
            lastError = "Garmin Connect no ha retornat cap dispositiu compatible."
            return
        }
        configure(selected)
        saveDevice(selected)
    }

    /// Returns whether an open watch app was sent the reading.
    @discardableResult
    func send(_ reading: GlucoseReading, history: [GlucoseSample] = [], metrics: CareLinkMetrics? = nil) -> Bool {
        guard device != nil, !apps.isEmpty, canSend else {
            lastError = "El Garmin encara no està preparat per rebre dades."
            return false
        }
        guard FreshnessPolicy.standard.isDisplayable(sourceTimestamp: reading.sourceTimestamp, now: Date()) else {
            sendStaleMiniMedStatusToGlance(reading, history: history, metrics: metrics)
            return false
        }
        pendingReading = reading
        pendingHistory = history
        pendingMetrics = metrics
        retryCount = 0
        return startSend(reading, history: history, metrics: metrics)
    }

    private func sendStaleMiniMedStatusToGlance(
        _ reading: GlucoseReading,
        history: [GlucoseSample],
        metrics: CareLinkMetrics?
    ) {
        guard let glanceApp, isListening(glanceApp),
              let updatedAt = metrics?.lastMedicalDeviceUpdate else {
            lastError = "No s’envia al Garmin perquè la lectura té més de 15 minuts."
            return
        }
        sdk?.sendMessage(
            reading.garminPayload(history: history, metrics: metrics),
            to: glanceApp,
            progress: { _, _ in },
            completion: { [weak self] result in
                Task { @MainActor in
                    guard let self else { return }
                    if result == .success {
                        let age = max(0, Int(Date().timeIntervalSince(updatedAt) / 60))
                        self.lastError = "Glance avisat: MiniMed no envia dades des de fa \(age) minuts."
                    } else {
                        self.lastError = "No s’ha pogut enviar l’avís MiniMed al Glance."
                    }
                }
            },
            isTransient: false
        )
        lastError = "Enviant al Glance l’avís de MiniMed sense dades recents."
    }

    func setAutoSync(enabled: Bool, interval: Int? = nil) {
        let safeInterval = [5, 10, 15, 30].contains(interval ?? autoSyncInterval) ? (interval ?? autoSyncInterval) : 5
        autoSyncEnabled = enabled
        autoSyncInterval = safeInterval
        UserDefaults.standard.set(enabled, forKey: "garmin.autoSync.enabled")
        UserDefaults.standard.set(safeInterval, forKey: "garmin.autoSync.interval")
        sendAutoSyncConfiguration()
    }

    @discardableResult
    private func startSend(_ reading: GlucoseReading, history: [GlucoseSample], metrics: CareLinkMetrics?) -> Bool {
        let targets = apps.filter(isListening)
        guard !targets.isEmpty else {
            lastError = L10n.t(
                "El rellotge rep la lectura quan obres el Glance o durant una activitat amb el Data Field.",
                "El reloj recibe la lectura cuando abres el Glance o durante una actividad con el Data Field.",
                "The watch gets the reading when you open the Glance or during an activity with the Data Field.")
            return false
        }
        status = .sending
        lastError = nil
        let attemptID = UUID()
        sendAttemptID = attemptID
        pendingSendCompletions = targets.count
        successfulSendCompletions = 0
        failedSendResultCode = nil
        lastAttemptID = attemptID
        unanswered = Set(targets.map(appName))
        attemptAnswered = false

        for app in targets {
            let name = appName(app)
            sdk?.sendMessage(
                reading.garminPayload(history: history, metrics: metrics),
                to: app,
                progress: { _, _ in },
                completion: { [weak self] result in
                    Task { @MainActor in
                        guard let self else { return }
                        if self.lastAttemptID == attemptID {
                            self.unanswered.remove(name)
                            if result == .success { self.attemptAnswered = true; self.sendsWithoutDelivery = 0 }
                            self.onSendResult?(name + ": " + (result == .success
                                ? L10n.t("rebut al rellotge", "recibido en el reloj", "received by the watch")
                                : L10n.t("rebutjat", "rechazado", "rejected") + " (" + NSStringFromSendMessageResult(result) + ")"))
                        }
                        self.recordSendCompletion(result, attemptID: attemptID)
                    }
                },
                isTransient: false
            )
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard let self, self.lastAttemptID == attemptID else { return }
            if !self.unanswered.isEmpty {
                self.onSendResult?(self.unanswered.sorted().joined(separator: ", ") + ": "
                    + L10n.t("Garmin no ha respost en 30 s", "Garmin no ha respondido en 30 s", "no answer from Garmin in 30 s"))
            }
            // Only a watch that is connected and an app in the foreground can expect an answer
            // within 30 s: a watch away overnight, or an app iOS suspended, is not a stuck SDK.
            guard !self.attemptAnswered, self.status != .disconnected,
                  UIApplication.shared.applicationState == .active else { return }
            self.sendsWithoutDelivery += 1
            if self.sendsWithoutDelivery >= 3 { self.reconnect() }
        }

        // The SDK can keep its completion pending indefinitely when no Connect IQ
        // view is active. The message has already been handed to Garmin Connect,
        // so the UI must not remain blocked waiting for that callback.
        status = .queued
        lastError = L10n.t(
            "Missatge lliurat a Garmin Connect; esperant que \(displayDeviceName) el reculli.",
            "Mensaje entregado a Garmin Connect; esperando que \(displayDeviceName) lo recoja.",
            "Message delivered to Garmin Connect; waiting for \(displayDeviceName) to collect it."
        )
        return true
    }

    private func appName(_ app: IQApp) -> String { app.uuid == glanceUUID ? "Glance" : "Data Field" }

    /// Registers the watch and both apps again with the SDK, as a relaunch of the app does,
    /// and logs what Garmin Connect reports about each app.
    private func reconnect() {
        guard let device else { return }
        onSendResult?(L10n.t(
            "\(sendsWithoutDelivery) enviaments seguits sense arribar al rellotge: es torna a connectar amb Garmin",
            "\(sendsWithoutDelivery) envíos seguidos sin llegar al reloj: se vuelve a conectar con Garmin",
            "\(sendsWithoutDelivery) sends in a row did not reach the watch: reconnecting to Garmin"))
        sdk?.unregister(forAllAppMessages: self)
        configure(device)
        for app in apps {
            let name = appName(app)
            sdk?.getAppStatus(app) { [weak self] appStatus in
                let installed = appStatus?.isInstalled, version = appStatus?.version
                Task { @MainActor in
                    let state = installed.map {
                        $0 ? L10n.t("instal·lada", "instalada", "installed") + " (v\(version ?? 0))"
                            : L10n.t("no instal·lada al rellotge", "no instalada en el reloj", "not installed on the watch")
                    } ?? L10n.t("Garmin Connect no respon", "Garmin Connect no responde", "Garmin Connect does not answer")
                    self?.onSendResult?(name + ": " + state)
                }
            }
        }
    }

    private func configure(_ selected: IQDevice) {
        sendsWithoutDelivery = 0
        if let device {
            sdk?.unregister(forDeviceEvents: device, delegate: self)
        }
        device = selected
        deviceName = selected.friendlyName
        status = .connecting
        sdk?.register(forDeviceEvents: selected, delegate: self)
        let dataFieldApp = IQApp(uuid: dataFieldUUID, store: dataFieldUUID, device: selected)
        glanceApp = IQApp(uuid: glanceUUID, store: glanceUUID, device: selected)
        apps = [dataFieldApp, glanceApp].compactMap { $0 }
        for app in apps {
            sdk?.register(forAppMessages: app, delegate: self)
        }
        let currentStatus = sdk?.getDeviceStatus(selected) ?? .invalidDevice
        if currentStatus == .notConnected || currentStatus == .notFound || currentStatus == .bluetoothNotReady {
            status = .disconnected
        } else if currentStatus == .connected {
            status = .ready
        }
    }

    private func sendAutoSyncConfiguration() {
        guard let glanceApp, device != nil else {
            lastError = "Selecciona l’Enduro abans de configurar l’actualització automàtica."
            return
        }
        let payload: [String: Any] = [
            "v": 1,
            "cmd": "config",
            "enabled": autoSyncEnabled ? 1 : 0,
            "interval": autoSyncInterval
        ]
        sdk?.sendMessage(
            payload,
            to: glanceApp,
            progress: { _, _ in },
            completion: { [weak self] result in
                Task { @MainActor in
                    guard let self else { return }
                    if result == .success {
                        self.lastError = nil
                    } else {
                        self.lastError = "No s’ha pogut enviar la configuració automàtica a \(self.displayDeviceName)."
                    }
                }
            },
            isTransient: false
        )
    }

    private func saveDevice(_ selected: IQDevice) {
        UserDefaults.standard.set(selected.uuid.uuidString, forKey: "garmin.device.uuid")
        UserDefaults.standard.set(selected.modelName, forKey: "garmin.device.modelName")
        UserDefaults.standard.set(selected.friendlyName, forKey: "garmin.device.friendlyName")
        UserDefaults.standard.set(selected.partNumber, forKey: "garmin.device.partNumber")
    }

    private func initializeIfNeeded() {
        guard !isInitialized else { return }
        isInitialized = true
        sdk?.initialize(
            withUrlScheme: "glycosport",
            uiOverrideDelegate: nil,
            stateRestorationIdentifier: "com.katibu.glycosport.garmin"
        )
    }

    private func restoreDeviceIfAvailable() {
        let defaults = UserDefaults.standard
        guard let rawUUID = defaults.string(forKey: "garmin.device.uuid"),
              let uuid = UUID(uuidString: rawUUID),
              let modelName = defaults.string(forKey: "garmin.device.modelName"),
              let friendlyName = defaults.string(forKey: "garmin.device.friendlyName") else { return }
        let restored: IQDevice
        if let partNumber = defaults.string(forKey: "garmin.device.partNumber") {
            restored = IQDevice(id: uuid, modelName: modelName, friendlyName: friendlyName, partNumber: partNumber)
        } else {
            restored = IQDevice(id: uuid, modelName: modelName, friendlyName: friendlyName)
        }
        configure(restored)
    }

    private func recordSendCompletion(_ result: IQSendMessageResult, attemptID: UUID) {
        guard sendAttemptID == attemptID else { return }
        pendingSendCompletions -= 1
        if result == .success {
            successfulSendCompletions += 1
            finishSuccessfulSend()
            return
        } else {
            failedSendResultCode = result.rawValue
        }
        guard pendingSendCompletions == 0 else { return }
        finishSend()
    }

    private func finishSend() {
        if successfulSendCompletions > 0 {
            finishSuccessfulSend()
        } else {
            retryOrFail(message: "Garmin ha rebutjat l’enviament (\(failedSendResultCode ?? -1)).")
        }
    }

    private func finishSuccessfulSend() {
        sendAttemptID = nil
        pendingReading = nil
        status = .sent
        lastSentAt = Date()
        lastError = nil
    }

    private func retryOrFail(message: String) {
        sendAttemptID = nil
        guard retryCount < 1, let pendingReading else {
            status = device == nil ? .notSelected : .disconnected
            lastError = "\(message) \(displayDeviceName) no ha confirmat la recepció. Obre Garmin Connect i torna-ho a provar."
            return
        }
        retryCount += 1
        lastError = "Reintentant la connexió amb el Garmin…"
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, self.retryCount == 1 else { return }
            self.startSend(pendingReading, history: self.pendingHistory, metrics: self.pendingMetrics)
        }
    }

}

extension GarminBridge: IQDeviceEventDelegate {
    nonisolated func deviceStatusChanged(_ device: IQDevice!, status: IQDeviceStatus) {
        Task { @MainActor in
            switch status {
            case .connected:
                if self.status != .sending { self.status = .connecting }
            case .notConnected, .bluetoothNotReady: self.status = .disconnected
            case .notFound:
                self.status = .disconnected
                self.lastError = "L’Enduro desat no s’ha trobat. Comprova Bluetooth i Garmin Connect."
            default: break
            }
        }
    }

    nonisolated func deviceCharacteristicsDiscovered(_ device: IQDevice!) {
        Task { @MainActor in
            self.status = .ready
            self.lastError = nil
            if self.autoSyncEnabled {
                self.sendAutoSyncConfiguration()
            }
        }
    }
}

extension GarminBridge: IQAppMessageDelegate {
    nonisolated func receivedMessage(_ message: Any!, from app: IQApp!) {
        guard let payload = message as? [String: Any],
              (payload["v"] as? NSNumber)?.intValue == 1 || payload["v"] as? Int == 1,
              let command = payload["cmd"] as? String else { return }
        let source = payload["source"] as? String
        let fromDataField = app?.uuid == dataFieldUUID || source == "datafield"
        let fromOpenGlance = !fromDataField && command == "refresh" && source != "background"
        let safeData = ["activity", "intervention"].contains(command)
            ? try? JSONSerialization.data(withJSONObject: payload)
            : nil
        Task { @MainActor in
            if fromDataField { self.dataFieldAskedAt = Date() }
            if fromOpenGlance { self.glanceAskedAt = Date() }
            if command == "refresh" {
                // A refresh is an explicit request from the watch. Do not let a
                // previous queued delivery suppress the response.
                self.onRefreshRequested?(source)
            } else if command == "activity", let safeData,
                      let safePayload = try? JSONSerialization.jsonObject(with: safeData) as? [String: Any] {
                self.onActivitySample?(safePayload)
            } else if command == "intervention", let safeData,
                      let safePayload = try? JSONSerialization.jsonObject(with: safeData) as? [String: Any] {
                self.onIntervention?(safePayload)
            }
        }
    }
}

private extension GlucoseReading {
    func garminPayload(history: [GlucoseSample], metrics: CareLinkMetrics?) -> [String: Any] {
        var payload: [String: Any] = [
            "v": version,
            "sg": glucose,
            "unit": unit.rawValue,
            "trend": trend.rawValue,
            "ts": Int(sourceTimestamp.timeIntervalSince1970),
            "received": Int(receivedTimestamp.timeIntervalSince1970),
            "status": status.rawValue
        ]
        payload["lang"] = L10n.language
        // The user's target range, so the watch colours the value like the phone.
        let defaults = UserDefaults.standard
        payload["rl"] = defaults.object(forKey: GlucoseRange.lowKey) as? Int ?? GlucoseRange.defaultLow
        payload["rh"] = defaults.object(forKey: GlucoseRange.highKey) as? Int ?? GlucoseRange.defaultHigh
        let compactHistory = history.suffix(12).map {
            [Int($0.timestamp.timeIntervalSince1970), $0.glucose]
        }
        if !compactHistory.isEmpty {
            payload["h"] = compactHistory
        }
        if let metrics {
            if let value = metrics.activeInsulin { payload["iob"] = (value * 10).rounded() / 10 }
            if let value = metrics.temporaryTargetMinutes { payload["tt"] = value }
            if let value = metrics.timeInRange { payload["tir"] = Int(value.rounded()) }
            if let value = metrics.aboveRange { payload["hi"] = Int(value.rounded()) }
            if let value = metrics.belowRange { payload["lo"] = Int(value.rounded()) }
            if let value = metrics.averageGlucose { payload["avg"] = Int(value.rounded()) }
            if let value = metrics.reservoirUnits { payload["ru"] = (value * 10).rounded() / 10 }
            if let value = metrics.pumpBatteryLevel { payload["pb"] = Int(value.rounded()) }
            if let value = metrics.sensorState { payload["ss"] = value }
            if let value = metrics.sensorBatteryLevel { payload["sb"] = Int(value.rounded()) }
            if let value = metrics.sensorRemainingMinutes { payload["sd"] = value }
            if let value = metrics.nextCalibrationMinutes { payload["sc"] = value }
            if let value = metrics.sensorCalibrationFree { payload["sf"] = value ? 1 : 0 }
            if let value = metrics.sensorInRange { payload["sr"] = value ? 1 : 0 }
            if let value = metrics.lastMedicalDeviceUpdate {
                payload["mu"] = Int(value.timeIntervalSince1970)
            }
        }
        return payload
    }
}
