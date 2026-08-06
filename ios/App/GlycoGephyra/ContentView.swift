import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showsCareLinkLogin = false

    var body: some View {
        NavigationStack {
            List {
                Section("Lectura") {
                    if let reading = model.reading {
                        ReadingDetails(
                            reading: reading,
                            sourceName: model.sourceName,
                            metrics: model.careLinkMetrics
                        )
                        LabeledContent("Font", value: model.sourceName)
                    } else {
                        Text("Encara no hi ha cap lectura.")
                            .foregroundStyle(.secondary)
                    }

                    Button("Generar 112 ↘") {
                        Task { await model.refresh() }
                    }
                }

                Section("Garmin") {
                    LabeledContent("Estat", value: model.garminBridge.status.description)
                    if let deviceName = model.garminBridge.deviceName {
                        LabeledContent("Dispositiu", value: deviceName)
                    }
                    Button("Seleccionar dispositiu") {
                        model.garminBridge.selectDevice()
                    }
                    Button {
                        model.sendToGarmin()
                    } label: {
                        switch model.garminBridge.status {
                        case .sending:
                            HStack {
                                ProgressView()
                                Text("Enviant a \(model.garminBridge.displayDeviceName)…")
                            }
                        case .sent:
                            Label("Enviat a \(model.garminBridge.displayDeviceName)", systemImage: "checkmark.circle.fill")
                        case .queued:
                            Label("Lliurat a Garmin Connect", systemImage: "clock.badge.checkmark")
                        default:
                            Label("Enviar a \(model.garminBridge.displayDeviceName)", systemImage: "paperplane")
                        }
                    }
                    .disabled(
                        model.reading == nil ||
                        !model.garminBridge.canSend ||
                        model.garminBridge.status == .sending
                    )

                    if let sentAt = model.garminBridge.lastSentAt {
                        Text("Última lectura enviada a \(model.garminBridge.displayDeviceName) a les \(sentAt.formatted(date: .omitted, time: .shortened)).")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }

                    Toggle(
                        "Actualització automàtica del Glance",
                        isOn: Binding(
                            get: { model.garminBridge.autoSyncEnabled },
                            set: { model.garminBridge.setAutoSync(enabled: $0) }
                        )
                    )

                    if model.garminBridge.autoSyncEnabled {
                        Picker(
                            "Interval",
                            selection: Binding(
                                get: { model.garminBridge.autoSyncInterval },
                                set: { model.garminBridge.setAutoSync(enabled: true, interval: $0) }
                            )
                        ) {
                            ForEach([5, 10, 15, 30], id: \.self) { minutes in
                                Text("Cada \(minutes) min").tag(minutes)
                            }
                        }
                        Button("Tornar a enviar la configuració") {
                            model.garminBridge.resendAutoSyncConfiguration()
                        }
                        Text("L’Enduro intentarà demanar una lectura amb aquest interval. Garmin i iOS poden ajornar les execucions en segon pla.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                CareLinkSection(
                    session: model.careLinkSession,
                    isLoading: model.careLinkIsLoading,
                    metrics: model.careLinkMetrics,
                    sensorDiagnostics: model.careLinkSensorDiagnostics,
                    fieldPaths: model.careLinkFieldPaths,
                    onConnect: {
                        model.careLinkSession.beginLogin()
                        showsCareLinkLogin = true
                    },
                    onRefresh: { await model.refreshFromCareLink() },
                    onRefreshAndSend: { await model.refreshCareLinkAndSend() }
                )

                if let error = model.lastError ?? model.garminBridge.lastError {
                    Section("Diagnòstic") {
                        Text(error).foregroundStyle(.red)
                    }
                }

                Section {
                    Text("Només lectura. Aquesta app no substitueix la bomba ni les alarmes oficials i no s'ha d'utilitzar per prendre decisions terapèutiques.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("GlycoGephyra")
            .sensoryFeedback(.success, trigger: model.garminBridge.lastSentAt)
            .sheet(isPresented: $showsCareLinkLogin) {
                CareLinkLoginView(session: model.careLinkSession)
            }
        }
    }
}

private struct ReadingDetails: View {
    let reading: GlucoseReading
    let sourceName: String
    let metrics: CareLinkMetrics?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let ageMinutes = max(0, Int(context.date.timeIntervalSince(reading.sourceTimestamp) / 60))
            let uploadAgeMinutes = metrics?.lastMedicalDeviceUpdate.map {
                max(0, Int(context.date.timeIntervalSince($0) / 60))
            }
            let careLinkHasNoRecentData = sourceName == "CareLink" &&
                (uploadAgeMinutes.map { $0 > 10 } ?? (ageMinutes > 10))
            if careLinkHasNoRecentData {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Sense dades recents del servidor CareLink", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    if let updatedAt = metrics?.lastMedicalDeviceUpdate,
                       let uploadAgeMinutes {
                        Text("Última pujada MiniMed: \(updatedAt.formatted(date: .omitted, time: .shortened)) · fa \(uploadAgeMinutes) min")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("L’última lectura disponible té \(ageMinutes) minuts.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Group {
                    LabeledContent("Glucosa", value: "\(reading.glucose) \(reading.unit == .mgdl ? "mg/dL" : "mmol/L")")
                    LabeledContent("Tendència", value: reading.trend.symbol)
                    LabeledContent("Antiguitat", value: "\(ageMinutes) min")
                    LabeledContent("Estat", value: "Actual")
                }
            }
        }
    }
}

private struct CareLinkSection: View {
    @ObservedObject var session: CareLinkSession
    let isLoading: Bool
    let metrics: CareLinkMetrics?
    let sensorDiagnostics: [String]
    let fieldPaths: [String]
    let onConnect: () -> Void
    let onRefresh: () async -> Void
    let onRefreshAndSend: () async -> Void

    var body: some View {
        Section("CareLink") {
            LabeledContent("Estat", value: session.status.description)
            if let error = session.lastError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if session.status == .connected {
                if let metrics {
                    CareLinkUploadStatus(metrics: metrics)
                }
                Button {
                    Task { await onRefresh() }
                } label: {
                    if isLoading {
                        HStack {
                            ProgressView()
                            Text("Llegint CareLink…")
                        }
                    } else {
                        Text("Llegir última glucosa")
                    }
                }
                .disabled(isLoading)
                Button("Actualitzar i enviar al Garmin") {
                    Task { await onRefreshAndSend() }
                }
                .disabled(isLoading)
                Button("Desconnectar CareLink", role: .destructive) {
                    session.disconnect()
                }
            } else {
                Button("Connectar CareLink Espanya") {
                    onConnect()
                }
            }
            Text("El login es fa al web oficial de CareLink. GlycoGephyra no desa la contrasenya; només conserva el token de sessió al Keychain.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if !sensorDiagnostics.isEmpty {
                DisclosureGroup("Diagnòstic del sensor") {
                    Text(sensorDiagnostics.joined(separator: "\n"))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Text("Només inclou camps tècnics del sensor; no mostra credencials ni identificadors personals.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if !fieldPaths.isEmpty {
                DisclosureGroup("Camps disponibles (diagnòstic segur)") {
                    Text(fieldPaths.joined(separator: "\n"))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Text("Només es mostren noms de camps. No s’hi inclouen valors, credencials, identificadors ni números de sèrie.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct CareLinkUploadStatus: View {
    let metrics: CareLinkMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let updatedAt = metrics.lastMedicalDeviceUpdate {
                let ageMinutes = max(0, Int(Date().timeIntervalSince(updatedAt) / 60))
                    LabeledContent(
                        "Última pujada MiniMed",
                        value: "\(updatedAt.formatted(date: .omitted, time: .shortened)) · fa \(ageMinutes) min"
                    )
                    .foregroundStyle(ageMinutes > 10 ? .orange : .green)
                    if ageMinutes > 10 {
                        Label("MiniMed Mobile no està enviant dades recents a CareLink.", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } else {
                    LabeledContent("Última pujada MiniMed", value: "Sense informació")
                        .foregroundStyle(.secondary)
                }
                if let conduitAt = metrics.lastConduitUpdate {
                    LabeledContent(
                        "Últim contacte conduit",
                        value: conduitAt.formatted(date: .omitted, time: .shortened)
                    )
                }
                if let state = metrics.pumpCommunicationState, !state.isEmpty {
                    LabeledContent("Comunicació bomba", value: state)
                }
                if let inRange = metrics.medicalDeviceInRange {
                    LabeledContent("Bomba a l’abast", value: inRange ? "Sí" : "No")
                        .foregroundStyle(inRange ? Color.primary : Color.orange)
                }
                if let inRange = metrics.conduitInRange {
                    LabeledContent("Conduit a l’abast", value: inRange ? "Sí" : "No")
                        .foregroundStyle(inRange ? Color.primary : Color.orange)
            }
        }
    }
}

private extension GlucoseReading.Trend {
    var symbol: String {
        switch self {
        case .doubleUp: "⇈"
        case .up: "↑"
        case .upRight: "↗"
        case .flat: "→"
        case .downRight: "↘"
        case .down: "↓"
        case .doubleDown: "⇊"
        case .unknown: "?"
        }
    }
}
