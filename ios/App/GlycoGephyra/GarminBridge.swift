import ConnectIQ
import Foundation

@MainActor
final class GarminBridge: NSObject, ObservableObject {
    enum Status: Equatable {
        case notSelected, disconnected, connecting, ready, sending, sent

        var description: String {
            switch self {
            case .notSelected: "Sense dispositiu"
            case .disconnected: "Desconnectat"
            case .connecting: "Connectant"
            case .ready: "Preparat"
            case .sending: "Enviant"
            case .sent: "Enviat"
            }
        }
    }

    @Published private(set) var status: Status = .notSelected
    @Published private(set) var deviceName: String?
    @Published private(set) var lastError: String?
    @Published private(set) var lastSentAt: Date?

    var canSend: Bool { status == .ready || status == .sent }

    private lazy var sdk = ConnectIQ.sharedInstance()
    private let watchAppUUID = UUID(uuidString: "3e74eb5a-e908-43ac-a501-6ffbe9d2eeb1")!
    private var device: IQDevice?
    private var app: IQApp?
    private var isInitialized = false
    private var sendAttemptID: UUID?

    override init() {
        super.init()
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

    func send(_ reading: GlucoseReading) {
        guard Date().timeIntervalSince(reading.sourceTimestamp) <= 600 else {
            lastError = "No s’envia al Garmin perquè la lectura té més de 10 minuts."
            return
        }
        guard let app, canSend else {
            lastError = "El Garmin encara no està preparat per rebre dades."
            return
        }
        status = .sending
        lastError = nil
        let attemptID = UUID()
        sendAttemptID = attemptID

        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self,
                  self.sendAttemptID == attemptID,
                  self.status == .sending else { return }
            self.sendAttemptID = nil
            self.status = .ready
            self.lastError = "El Garmin no ha confirmat l’enviament. Comprova Garmin Connect i torna-ho a provar."
        }

        sdk?.sendMessage(
            reading.garminPayload,
            to: app,
            progress: { _, _ in },
            completion: { [weak self] result in
                Task { @MainActor in
                    guard let self else { return }
                    guard self.sendAttemptID == attemptID else { return }
                    self.sendAttemptID = nil
                    if result == .success {
                        self.status = .sent
                        self.lastSentAt = Date()
                    } else {
                        self.status = .ready
                        self.lastError = "Garmin ha rebutjat o no ha completat l'enviament (\(result.rawValue))."
                    }
                }
            },
            isTransient: false
        )
    }

    private func configure(_ selected: IQDevice) {
        device = selected
        deviceName = selected.friendlyName
        status = .connecting
        sdk?.register(forDeviceEvents: selected, delegate: self)
        app = IQApp(uuid: watchAppUUID, store: watchAppUUID, device: selected)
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
            withUrlScheme: "glycogephyra",
            uiOverrideDelegate: nil,
            stateRestorationIdentifier: nil
        )
    }

}

extension GarminBridge: IQDeviceEventDelegate {
    nonisolated func deviceStatusChanged(_ device: IQDevice!, status: IQDeviceStatus) {
        Task { @MainActor in
            switch status {
            case .connected: self.status = .connecting
            case .notConnected, .bluetoothNotReady: self.status = .disconnected
            default: break
            }
        }
    }

    nonisolated func deviceCharacteristicsDiscovered(_ device: IQDevice!) {
        Task { @MainActor in
            self.status = .ready
            self.lastError = nil
        }
    }
}

private extension GlucoseReading {
    var garminPayload: [String: Any] {
        [
            "v": version,
            "sg": glucose,
            "unit": unit.rawValue,
            "trend": trend.rawValue,
            "ts": Int(sourceTimestamp.timeIntervalSince1970),
            "received": Int(receivedTimestamp.timeIntervalSince1970),
            "status": status.rawValue
        ]
    }
}
