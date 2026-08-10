import SwiftUI

enum L10n {
    static var language: String {
        let code = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if code.hasPrefix("ca") { return "ca" }
        if code.hasPrefix("es") { return "es" }
        return "en"
    }

    static func t(_ ca: String, _ es: String, _ en: String) -> String {
        switch language {
        case "ca": ca
        case "es": es
        default: en
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showsCareLinkLogin = false

    var body: some View {
        NavigationStack {
            List {
                Section(L10n.t("Lectura", "Lectura", "Reading")) {
                    if let reading = model.reading {
                        ReadingDetails(
                            reading: reading,
                            sourceName: model.sourceName,
                            metrics: model.careLinkMetrics
                        )
                        LabeledContent(L10n.t("Font", "Fuente", "Source"), value: model.sourceName)
                    } else {
                        Text(L10n.t("Encara no hi ha cap lectura.", "Todavía no hay ninguna lectura.", "There is no reading yet."))
                            .foregroundStyle(.secondary)
                    }

                    Button("Generar 112 ↘") {
                        Task { await model.refresh() }
                    }
                }

                Section("Garmin") {
                    LabeledContent(L10n.t("Estat", "Estado", "Status"), value: model.garminBridge.status.description)
                    if let deviceName = model.garminBridge.deviceName {
                        LabeledContent(L10n.t("Dispositiu", "Dispositivo", "Device"), value: deviceName)
                    }
                    Button(L10n.t("Seleccionar dispositiu", "Seleccionar dispositivo", "Select device")) {
                        model.garminBridge.selectDevice()
                    }
                    Button {
                        model.sendToGarmin()
                    } label: {
                        switch model.garminBridge.status {
                        case .sending:
                            HStack {
                                ProgressView()
                                Text(L10n.t("Enviant a", "Enviando a", "Sending to") + " \(model.garminBridge.displayDeviceName)…")
                            }
                        case .sent:
                            Label(L10n.t("Enviat a", "Enviado a", "Sent to") + " \(model.garminBridge.displayDeviceName)", systemImage: "checkmark.circle.fill")
                        case .queued:
                            Label(L10n.t("Lliurat a Garmin Connect", "Entregado a Garmin Connect", "Delivered to Garmin Connect"), systemImage: "clock.badge.checkmark")
                        default:
                            Label(L10n.t("Enviar a", "Enviar a", "Send to") + " \(model.garminBridge.displayDeviceName)", systemImage: "paperplane")
                        }
                    }
                    .disabled(
                        model.reading == nil ||
                        !model.garminBridge.canSend ||
                        model.garminBridge.status == .sending
                    )

                    if let sentAt = model.garminBridge.lastSentAt {
                        Text(L10n.t("Última lectura enviada a", "Última lectura enviada a", "Last reading sent to") + " \(model.garminBridge.displayDeviceName) · \(sentAt.formatted(date: .omitted, time: .shortened))")
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }

                    Toggle(
                        L10n.t("Actualització automàtica del Glance", "Actualización automática del Glance", "Automatic Glance updates"),
                        isOn: Binding(
                            get: { model.garminBridge.autoSyncEnabled },
                            set: { model.garminBridge.setAutoSync(enabled: $0) }
                        )
                    )

                    if model.garminBridge.autoSyncEnabled {
                        Picker(
                            L10n.t("Interval", "Intervalo", "Interval"),
                            selection: Binding(
                                get: { model.garminBridge.autoSyncInterval },
                                set: { model.garminBridge.setAutoSync(enabled: true, interval: $0) }
                            )
                        ) {
                            ForEach([5, 10, 15, 30], id: \.self) { minutes in
                                Text(L10n.t("Cada", "Cada", "Every") + " \(minutes) min").tag(minutes)
                            }
                        }
                        Button(L10n.t("Tornar a enviar la configuració", "Volver a enviar la configuración", "Resend configuration")) {
                            model.garminBridge.resendAutoSyncConfiguration()
                        }
                        Text(L10n.t("L’Enduro intentarà demanar una lectura amb aquest interval. Garmin i iOS poden ajornar les execucions en segon pla.", "El Enduro intentará solicitar una lectura con este intervalo. Garmin e iOS pueden aplazar las ejecuciones en segundo plano.", "The Enduro will request a reading at this interval. Garmin and iOS may defer background execution."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                ActivityAnalysisSection(log: model.activityLog)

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
                    Section(L10n.t("Diagnòstic", "Diagnóstico", "Diagnostics")) {
                        Text(error).foregroundStyle(.red)
                    }
                }

                Section {
                    Text(L10n.t("Només lectura. Aquesta app no substitueix la bomba ni les alarmes oficials i no s'ha d'utilitzar per prendre decisions terapèutiques.", "Solo lectura. Esta app no sustituye la bomba ni las alarmas oficiales y no debe utilizarse para tomar decisiones terapéuticas.", "Read only. This app does not replace the pump or official alarms and must not be used to make therapy decisions."))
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

private struct ActivityAnalysisSection: View {
    @ObservedObject var log: ActivityLog

    var body: some View {
        Section(L10n.t("Activitat i glucosa", "Actividad y glucosa", "Activity and glucose")) {
            if let summary = log.currentSummary {
                LabeledContent(L10n.t("Tipus estimat", "Tipo estimado", "Estimated type"), value: summary.classification.title)
                Text(summary.classificationReason)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                LabeledContent(L10n.t("Durada", "Duración", "Duration"), value: "\(summary.durationMinutes) min")
                if let value = summary.averageHeartRate {
                    LabeledContent(L10n.t("Freqüència cardíaca mitjana", "Frecuencia cardíaca media", "Average heart rate"), value: "\(value) bpm")
                }
                if let value = summary.averageGlucose {
                    LabeledContent(L10n.t("Glucosa mitjana", "Glucosa media", "Average glucose"), value: "\(value) mg/dL")
                }
                if let initial = summary.initialGlucose, let latest = summary.latestGlucose {
                    LabeledContent(L10n.t("Glucosa inicial → actual", "Glucosa inicial → actual", "Initial → current glucose"), value: "\(initial) → \(latest)")
                }
                if let change = summary.glucoseChange {
                    LabeledContent(L10n.t("Variació", "Variación", "Change"), value: String(format: "%+d mg/dL", change))
                }
                Text(L10n.t("\(summary.sampleCount) mostres locals correlacionades. La classificació és orientativa i no és una recomanació terapèutica.", "\(summary.sampleCount) muestras locales correlacionadas. La clasificación es orientativa y no es una recomendación terapéutica.", "\(summary.sampleCount) correlated local samples. Classification is indicative and is not therapeutic advice."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if log.summaries.count > 1 {
                    DisclosureGroup(L10n.t("Historial d’activitats", "Historial de actividades", "Activity history")) {
                        ForEach(Array(log.summaries.prefix(20).enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.activityName).font(.headline)
                                Text(item.startedAt.formatted(date: .abbreviated, time: .shortened))
                                Text("\(item.durationMinutes) min · \(item.classification.title)")
                                if let temperature = item.averageTemperature {
                                    Text(String(format: "%.1f °C", temperature))
                                }
                                if let initial = item.initialGlucose, let latest = item.latestGlucose {
                                    Text("\(initial) → \(latest) mg/dL")
                                }
                            }
                            .font(.footnote)
                        }
                    }
                }
            } else {
                Text(L10n.t("Inicia una activitat amb el Data Field Glyco actiu. Les dades apareixeran aquí.", "Inicia una actividad con el Data Field Glyco activo. Los datos aparecerán aquí.", "Start an activity with the Glyco Data Field active. Data will appear here."))
                    .foregroundStyle(.secondary)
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
                    Label(L10n.t("Sense dades recents del servidor CareLink", "Sin datos recientes del servidor CareLink", "No recent data from the CareLink server"), systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    if let updatedAt = metrics?.lastMedicalDeviceUpdate,
                       let uploadAgeMinutes {
                        Text(L10n.t("Última pujada MiniMed", "Última subida de MiniMed", "Last MiniMed upload") + ": \(updatedAt.formatted(date: .omitted, time: .shortened)) · " + L10n.t("fa", "hace", "") + " \(uploadAgeMinutes) min")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(L10n.t("L’última lectura disponible té \(ageMinutes) minuts.", "La última lectura disponible tiene \(ageMinutes) minutos.", "The latest available reading is \(ageMinutes) minutes old."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Group {
                    LabeledContent(L10n.t("Glucosa", "Glucosa", "Glucose"), value: "\(reading.glucose) \(reading.unit == .mgdl ? "mg/dL" : "mmol/L")")
                    LabeledContent(L10n.t("Tendència", "Tendencia", "Trend"), value: reading.trend.symbol)
                    LabeledContent(L10n.t("Antiguitat", "Antigüedad", "Age"), value: "\(ageMinutes) min")
                    LabeledContent(L10n.t("Estat", "Estado", "Status"), value: L10n.t("Actual", "Actual", "Current"))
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
            LabeledContent(L10n.t("Estat", "Estado", "Status"), value: session.status.description)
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
                            Text(L10n.t("Llegint CareLink…", "Leyendo CareLink…", "Reading CareLink…"))
                        }
                    } else {
                        Text(L10n.t("Llegir última glucosa", "Leer última glucosa", "Read latest glucose"))
                    }
                }
                .disabled(isLoading)
                Button(L10n.t("Actualitzar i enviar al Garmin", "Actualizar y enviar al Garmin", "Update and send to Garmin")) {
                    Task { await onRefreshAndSend() }
                }
                .disabled(isLoading)
                Button(L10n.t("Desconnectar CareLink", "Desconectar CareLink", "Disconnect CareLink"), role: .destructive) {
                    session.disconnect()
                }
            } else {
                Button(L10n.t("Connectar CareLink Espanya", "Conectar CareLink España", "Connect CareLink Spain")) {
                    onConnect()
                }
            }
            Text(L10n.t("El login es fa al web oficial de CareLink. GlycoGephyra no desa la contrasenya; només conserva el token de sessió al Keychain.", "El inicio de sesión se realiza en la web oficial de CareLink. GlycoGephyra no guarda la contraseña; solo conserva el token de sesión en el llavero.", "Sign-in takes place on the official CareLink website. GlycoGephyra does not store your password; it only keeps the session token in Keychain."))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if !sensorDiagnostics.isEmpty {
                DisclosureGroup(L10n.t("Diagnòstic del sensor", "Diagnóstico del sensor", "Sensor diagnostics")) {
                    Text(sensorDiagnostics.joined(separator: "\n"))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Text(L10n.t("Només inclou camps tècnics del sensor; no mostra credencials ni identificadors personals.", "Solo incluye campos técnicos del sensor; no muestra credenciales ni identificadores personales.", "Only technical sensor fields are included; credentials and personal identifiers are never shown."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if !fieldPaths.isEmpty {
                DisclosureGroup(L10n.t("Camps disponibles (diagnòstic segur)", "Campos disponibles (diagnóstico seguro)", "Available fields (safe diagnostics)")) {
                    Text(fieldPaths.joined(separator: "\n"))
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                    Text(L10n.t("Només es mostren noms de camps. No s’hi inclouen valors, credencials, identificadors ni números de sèrie.", "Solo se muestran nombres de campos. No se incluyen valores, credenciales, identificadores ni números de serie.", "Only field names are shown. Values, credentials, identifiers and serial numbers are excluded."))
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
                        L10n.t("Última pujada MiniMed", "Última subida de MiniMed", "Last MiniMed upload"),
                        value: "\(updatedAt.formatted(date: .omitted, time: .shortened)) · " + L10n.t("fa", "hace", "") + " \(ageMinutes) min"
                    )
                    .foregroundStyle(ageMinutes > 10 ? .orange : .green)
                    if ageMinutes > 10 {
                        Label(L10n.t("MiniMed Mobile no està enviant dades recents a CareLink.", "MiniMed Mobile no está enviando datos recientes a CareLink.", "MiniMed Mobile is not sending recent data to CareLink."), systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } else {
                    LabeledContent(L10n.t("Última pujada MiniMed", "Última subida de MiniMed", "Last MiniMed upload"), value: L10n.t("Sense informació", "Sin información", "No information"))
                        .foregroundStyle(.secondary)
                }
                if let conduitAt = metrics.lastConduitUpdate {
                    LabeledContent(
                        L10n.t("Últim contacte conduit", "Último contacto del conduit", "Last conduit contact"),
                        value: conduitAt.formatted(date: .omitted, time: .shortened)
                    )
                }
                if let state = metrics.pumpCommunicationState, !state.isEmpty {
                    LabeledContent(L10n.t("Comunicació bomba", "Comunicación de la bomba", "Pump communication"), value: state)
                }
                if let inRange = metrics.medicalDeviceInRange {
                    LabeledContent(L10n.t("Bomba a l’abast", "Bomba al alcance", "Pump in range"), value: inRange ? L10n.t("Sí", "Sí", "Yes") : L10n.t("No", "No", "No"))
                        .foregroundStyle(inRange ? Color.primary : Color.orange)
                }
                if let inRange = metrics.conduitInRange {
                    LabeledContent(L10n.t("Conduit a l’abast", "Conduit al alcance", "Conduit in range"), value: inRange ? L10n.t("Sí", "Sí", "Yes") : L10n.t("No", "No", "No"))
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
