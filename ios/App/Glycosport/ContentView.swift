import SwiftUI
import Charts
import UniformTypeIdentifiers
import UIKit

enum L10n {
    static var language: String {
        let override = UserDefaults.standard.string(forKey: "app.language") ?? "system"
        if override != "system" { return override }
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

    /// Dates and times in the app's language, not the phone's.
    static var locale: Locale { Locale(identifier: language) }
}

extension FormatStyle where Self == Date.FormatStyle {
    /// Like `.formatted(date:time:)`, in the app's language.
    static func app(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> Date.FormatStyle {
        Date.FormatStyle(date: date, time: time, locale: L10n.locale)
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("app.language") private var language = "system"
    @State private var selection: AppTab = .now
    @State private var showsRequiredCareLinkLogin = false
    @State private var hasPresentedCareLinkLogin = false

    var body: some View {
        // Every tab stays alive, so switching is instant and keeps each tab's
        // scroll position and navigation.
        ZStack {
            ForEach(AppTab.allCases) { tab in
                page(tab)
                    .opacity(selection == tab ? 1 : 0)
                    .allowsHitTesting(selection == tab)
                    .accessibilityHidden(selection != tab)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            GlycosportTabBar(selection: $selection)
        }
        .sensoryFeedback(.selection, trigger: selection)
        .id(language)
        .onAppear { presentCareLinkLoginIfNeeded(model.careLinkSession.status) }
        .onChange(of: model.careLinkSession.status) { _, status in
            presentCareLinkLoginIfNeeded(status)
            if status == .connected {
                Task { await model.refreshFromCareLink() }
            }
        }
        .sheet(isPresented: $showsRequiredCareLinkLogin) {
            if model.careLinkSession.prefersConnect {
                CareLinkConnectLoginView(session: model.careLinkSession)
            } else {
                CareLinkLoginView(session: model.careLinkSession)
            }
        }
    }

    @ViewBuilder
    private func page(_ tab: AppTab) -> some View {
        switch tab {
        case .now: DashboardView()
        case .sessions: SessionsView()
        case .settings: SettingsView()
        }
    }

    private func presentCareLinkLoginIfNeeded(_ status: CareLinkSession.Status) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demoReading") { return }   // simulator screenshots
        #endif
        guard !hasPresentedCareLinkLogin, status == .disconnected || status == .sessionExpired else { return }
        hasPresentedCareLinkLogin = true
        model.careLinkSession.beginLogin()
        showsRequiredCareLinkLogin = true
    }
}

private struct DashboardView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header

                if !model.connectivity.isOnline {
                    OfflineBanner()
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.warningGround, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                // Order: current value, therapy, 24 h chart, data path.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    VStack(alignment: .leading, spacing: 14) {
                        if let reading = model.reading {
                            GlucoseHeroCard(reading: reading, now: context.date)
                            if model.connectivity.isOnline, model.careLinkSession.status == .connected,
                               let upload = model.careLinkMetrics?.lastMedicalDeviceUpdate,
                               context.date.timeIntervalSince(upload) > 15 * 60 {
                                UploadGapNotice(lastUpload: upload)
                            }
                            if model.sourceName != "CareLink" {
                                Text(L10n.t("Font", "Fuente", "Source") + ": " + model.sourceName)
                                    .font(.plex(.footnote))
                                    .foregroundStyle(Theme.warning)
                            }
                        } else {
                            Text(L10n.t("Encara no hi ha cap lectura.", "Todavía no hay ninguna lectura.", "There is no reading yet."))
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .glycosportInstrument()
                }

                VStack(spacing: 12) {
                    therapyRow(
                        L10n.t("Insulina activa", "Insulina activa", "Active insulin"),
                        value: model.careLinkMetrics?.activeInsulin.map { String(format: "%.1f U", $0) } ?? "—"
                    )
                    Theme.border.frame(height: 1)
                    therapyRow(
                        L10n.t("Objectiu temporal", "Objetivo temporal", "Temporary target"),
                        value: temporaryTargetDescription(model.careLinkMetrics?.temporaryTargetMinutes)
                    )
                }
                .glycosportCard()

                VStack(alignment: .leading, spacing: 10) {
                    GlucoseHistorySection(
                        careLinkHistory: model.readingHistory,
                        log: model.activityLog
                    )
                }
                .glycosportCard()

                TimelineView(.periodic(from: .now, by: 30)) { context in
                    DataPathView(status: DataPathStatus.evaluate(
                        reading: model.reading,
                        lastUpload: model.careLinkMetrics?.lastMedicalDeviceUpdate,
                        pumpInRange: model.careLinkMetrics?.medicalDeviceInRange,
                        isOnline: model.connectivity.isOnline,
                        careLinkStatus: model.careLinkSession.status,
                        lastSyncFailed: model.syncLog.events.last(where: { $0.outcome != .note }).map {
                            $0.outcome == .failed || $0.outcome == .offline
                        } ?? false,
                        garminStatus: model.garminBridge.status,
                        now: context.date
                    ))
                    .glycosportCard()
                }

                actions

                if let error = model.lastError ?? model.garminBridge.lastError {
                    Text(error)
                        .font(.plex(.footnote))
                        .foregroundStyle(Theme.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text(L10n.t("Informatiu. La bomba i les seves alarmes són sempre la referència. No s’ha d’utilitzar per prendre decisions terapèutiques.", "Informativo. La bomba y sus alarmas son siempre la referencia. No debe utilizarse para tomar decisiones terapéuticas.", "Informational. The pump and its alarms are always the reference. Do not use it to make therapy decisions."))
                    .font(.plex(.caption))
                    .foregroundStyle(Theme.tertiaryText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .sensoryFeedback(.success, trigger: model.garminBridge.lastSentAt)
    }

    private var header: some View {
        // The official lockup (mark over GLYCO SPORT), as tall as the title.
        HStack(alignment: .bottom) {
            Text(AppTab.now.title)
                .font(.plex(.title, .semibold))
                .foregroundStyle(Theme.text)
            Spacer()
            Image("LogoLockup")
                .resizable()
                .scaledToFit()
                .frame(height: 34)
                .foregroundStyle(Theme.brandInk)
                .accessibilityLabel("Glycosport")
        }
        .padding(.top, 8)
    }

    private func therapyRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.secondaryText)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.plex(.subheadline))
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button {
                // The full update: a new reading also reaches the watch, and it is logged.
                Task { _ = await model.performSync(trigger: .manual) }
            } label: {
                Group {
                    if model.careLinkIsLoading {
                        ProgressView().tint(Theme.background)
                    } else {
                        Label(L10n.t("Actualitzar", "Actualizar", "Update"), systemImage: "arrow.clockwise")
                    }
                }
                .font(.plex(.headline))
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Theme.background)
                .background(Theme.text, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.careLinkIsLoading)

            Button {
                Task { await model.refreshCareLinkAndSend() }
            } label: {
                Group {
                    switch model.garminBridge.status {
                    case .sending: ProgressView()
                    case .sent: Label(L10n.t("Enviat", "Enviado", "Sent"), systemImage: "checkmark.circle.fill")
                    case .queued: Label(L10n.t("Lliurat", "Entregado", "Delivered"), systemImage: "clock.badge.checkmark")
                    default: Label("Garmin", systemImage: "applewatch")
                    }
                }
                .font(.plex(.headline))
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(garminSendIsAvailable ? Theme.text : Theme.tertiaryText)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.border))
            }
            .buttonStyle(.plain)
            .disabled(!garminSendIsAvailable || model.garminBridge.status == .sending)
        }
    }

    private var garminSendIsAvailable: Bool {
        #if DEBUG
        if AppModel.demoConnected { return true }
        #endif
        return model.reading != nil && model.garminBridge.canSend && !model.careLinkIsLoading
    }

    private func temporaryTargetDescription(_ minutes: Int?) -> String {
        guard let minutes, minutes > 0 else {
            return L10n.t("No actiu", "No activo", "Not active")
        }
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        if hours > 0, remainingMinutes > 0 { return "\(hours) h \(remainingMinutes) min" }
        if hours > 0 { return "\(hours) h" }
        return "\(remainingMinutes) min"
    }
}

private struct GlucoseHistorySection: View {
    @AppStorage(GlucoseRange.lowKey) private var targetLow = GlucoseRange.defaultLow
    @AppStorage(GlucoseRange.highKey) private var targetHigh = GlucoseRange.defaultHigh
    let careLinkHistory: [GlucoseSample]
    @ObservedObject var log: ActivityLog

    private struct ChartPoint: Identifiable {
        let sample: StoredGlucoseSample
        let segment: Int
        var id: Date { sample.timestamp }
    }

    var body: some View {
        let window = selectedWindow
        let points = segmented(samples: normalized(samples: window.samples))
        let upperLimit = chartUpperLimit(points: points)

        Section(L10n.t("Glucosa · darreres 24 h", "Glucosa · últimas 24 h", "Glucose · last 24 h")) {
            if points.count >= 2 {
                Chart {
                    RectangleMark(
                        xStart: .value("start", window.start),
                        xEnd: .value("end", window.end),
                        yStart: .value("low", targetLow),
                        yEnd: .value("high", targetHigh)
                    )
                    .foregroundStyle(Color.green.opacity(0.18))

                    ForEach(points) { point in
                        LineMark(
                            x: .value(L10n.t("Hora", "Hora", "Time"), point.sample.timestamp),
                            y: .value(L10n.t("Glucosa", "Glucosa", "Glucose"), point.sample.glucose),
                            series: .value("segment", point.segment)
                        )
                        .foregroundStyle(SessionChartPalette.glucose)
                        .lineStyle(StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.linear)
                    }
                }
                .chartXScale(
                    domain: window.start...window.end,
                    range: .plotDimension(startPadding: 8, endPadding: 16)
                )
                .chartYScale(domain: 40...upperLimit)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: 6)) {
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.hour()).font(.plex(.caption2))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: yAxisValues(upperLimit: upperLimit)) {
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel().font(.plex(.caption2))
                    }
                }
                .frame(height: 180)
                .accessibilityLabel(L10n.t("Corba de glucosa", "Curva de glucosa", "Glucose curve"))
                HStack(spacing: 8) {
                    Text(window.start.formatted(.app(date: .abbreviated, time: .shortened)))
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.right")
                        .accessibilityHidden(true)
                    Spacer(minLength: 4)
                    Text(window.end.formatted(.app(date: .abbreviated, time: .shortened)))
                }
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .combine)
                Text(L10n.t(
                    "Finestra mòbil de 24 hores; els espais sense línia indiquen que CareLink no ha retornat lectures.",
                    "Ventana móvil de 24 horas; los espacios sin línea indican que CareLink no ha devuelto lecturas.",
                    "Rolling 24-hour window; gaps indicate that CareLink returned no readings."
                ))
                .font(.plex(.caption2))
                .foregroundStyle(.secondary)
            } else {
                Text(L10n.t(
                    "Calen almenys dues lectures guardades per dibuixar la corba.",
                    "Se necesitan al menos dos valores guardados para dibujar la curva.",
                    "At least two saved readings are needed to draw the curve."
                ))
                .foregroundStyle(.secondary)
            }
        }
    }

    private var selectedWindow: (start: Date, end: Date, samples: [StoredGlucoseSample]) {
        let now = Date()
        let start24 = now.addingTimeInterval(-24 * 60 * 60)
        // Use the series from the latest CareLink response whenever available.
        // The persisted store is intentionally broader (session reconciliation)
        // and must not alter the live dashboard curve by mixing repeated pulls.
        let liveSamples = careLinkHistory.map {
            StoredGlucoseSample(timestamp: $0.timestamp, glucose: $0.glucose)
        }
        let source = liveSamples.count >= 2 ? liveSamples : log.glucoseSamples
        let samples24 = source.filter { $0.timestamp >= start24 && $0.timestamp <= now }
        return (start24, now, samples24)
    }

    private func segmented(samples: [StoredGlucoseSample]) -> [ChartPoint] {
        var segment = 0
        var previous: Date?
        return samples.map { sample in
            if let previous, sample.timestamp.timeIntervalSince(previous) > 15 * 60 { segment += 1 }
            defer { previous = sample.timestamp }
            return ChartPoint(sample: sample, segment: segment)
        }
    }

    private func normalized(samples: [StoredGlucoseSample]) -> [StoredGlucoseSample] {
        let interval: TimeInterval = 5 * 60
        let grouped = Dictionary(grouping: samples) { sample in
            Int(sample.timestamp.timeIntervalSince1970 / interval)
        }
        return grouped.keys.sorted().compactMap { bucket in
            guard let values = grouped[bucket], !values.isEmpty else { return nil }
            let glucose = values.map(\.glucose).sorted()
            let median = glucose[glucose.count / 2]
            return StoredGlucoseSample(
                timestamp: Date(timeIntervalSince1970: (Double(bucket) + 0.5) * interval),
                glucose: median
            )
        }
    }

    private func chartUpperLimit(points: [ChartPoint]) -> Int {
        let maximum = points.map(\.sample.glucose).max() ?? 250
        if maximum > 300 { return 450 }
        if maximum > 250 { return 300 }
        return 250
    }

    private func yAxisValues(upperLimit: Int) -> [Int] {
        switch upperLimit {
        case 450: [40, 70, 100, 180, 300, 450]
        case 300: [40, 70, 100, 180, 250, 300]
        default: [40, 70, 100, 180, 250]
        }
    }
}

private struct SessionsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var pendingDeletion: ActivitySummary?
    @State private var visibleSessionCount = 10
    @State private var showsThreeMonthCleanup = false
    /// How many old sessions there were when the user chose to keep them: ask again only when more appear.
    @AppStorage("sessions.cleanupKeptCount") private var cleanupKeptCount = 0

    private var featuredSession: ActivitySummary? {
        model.activityLog.recentSummaries().first
    }

    private var remainingSessions: [ActivitySummary] {
        let featuredID = featuredSession?.id
        return model.activityLog.summaries.filter { $0.id != featuredID }
    }

    private var visibleSessions: [ActivitySummary] {
        Array(remainingSessions.prefix(visibleSessionCount))
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.activityLog.summaries.isEmpty {
                    ContentUnavailableView {
                        Label(L10n.t("Encara no hi ha sessions", "Todavía no hay sesiones", "No sessions yet"), systemImage: "figure.run")
                            .font(.plex(.title2, .semibold))
                    } description: {
                        Text(L10n.t("Inicia una activitat Garmin amb el Data Field Glyco.", "Inicia una actividad Garmin con el Data Field Glyco.", "Start a Garmin activity with the Glyco Data Field."))
                            .font(.plex(.body))
                    }
                } else {
                    List {
                        if let latest = featuredSession {
                            Section(L10n.t("Darreres 48 h", "Últimas 48 h", "Last 48 hours")) {
                                NavigationLink {
                                    SessionDetailView(
                                        summary: latest,
                                        samples: model.activityLog.samples(for: latest),
                                        sessionGlucose: model.activityLog.glucoseDuring(latest),
                                        postExerciseGlucose: model.activityLog.glucoseAfter(latest)
                                    )
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(latest.activityName).font(.plex(.headline))
                                        Text(latest.startedAt.formatted(.app(date: .abbreviated, time: .shortened)))
                                        Text("\(latest.durationMinutes) min · \(latest.classification.title)")
                                            .font(.plex(.caption)).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        } else {
                            Section(L10n.t("Darreres 48 h", "Últimas 48 h", "Last 48 hours")) {
                                Label(
                                    L10n.t("No s’han guardat sessions les darreres 48 h.", "No se han guardado sesiones en las últimas 48 h.", "No sessions have been saved in the last 48 hours."),
                                    systemImage: "clock.badge.exclamationmark"
                                )
                                .foregroundStyle(.secondary)
                            }
                        }
                        Section {
                            NavigationLink {
                                ComparisonsView()
                            } label: {
                                Label(L10n.t("Comparar sessions", "Comparar sesiones", "Compare sessions"), systemImage: "chart.xyaxis.line")
                            }
                            .disabled(model.activityLog.summaries.count < 2)
                        }
                        Section(L10n.t("Sessions guardades", "Sesiones guardadas", "Saved sessions")) {
                            ForEach(visibleSessions) { summary in
                                NavigationLink {
                                    SessionDetailView(
                                        summary: summary,
                                        samples: model.activityLog.samples(for: summary),
                                        sessionGlucose: model.activityLog.glucoseDuring(summary),
                                        postExerciseGlucose: model.activityLog.glucoseAfter(summary)
                                    )
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(summary.activityName).font(.plex(.headline))
                                        Text(summary.startedAt.formatted(.app(date: .abbreviated, time: .shortened))).foregroundStyle(.secondary)
                                        HStack {
                                            // Explicit colours: inherited tint could fall back to system blue.
                                            Label {
                                                Text("\(summary.durationMinutes) min")
                                            } icon: {
                                                Image(systemName: "clock").foregroundStyle(Theme.accent)
                                            }
                                            if let glucose = summary.averageGlucose {
                                                Label {
                                                    Text("\(glucose) mg/dL")
                                                } icon: {
                                                    Image(systemName: "drop.fill").foregroundStyle(Theme.clayRed)
                                                }
                                            }
                                        }.font(.plex(.caption))
                                    }
                                }
                                .swipeActions {
                                    Button(L10n.t("Eliminar", "Eliminar", "Delete"), role: .destructive) { pendingDeletion = summary }
                                }
                            }
                            if visibleSessionCount < remainingSessions.count {
                                HStack {
                                    Spacer()
                                    ProgressView(L10n.t("Carregant més sessions…", "Cargando más sesiones…", "Loading more sessions…"))
                                        .onAppear { visibleSessionCount += 10 }
                                    Spacer()
                                }
                                .accessibilityLabel(L10n.t("Carregant més sessions", "Cargando más sesiones", "Loading more sessions"))
                            }
                        }
                    }
                }
            }
            .glycosportScreen()
            .navigationTitle(L10n.t("Sessions", "Sesiones", "Sessions"))
            .alert(
                L10n.t("Eliminar aquesta sessió?", "¿Eliminar esta sesión?", "Delete this session?"),
                isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
            ) {
                Button(L10n.t("Eliminar definitivament", "Eliminar definitivamente", "Delete permanently"), role: .destructive) {
                    if let pendingDeletion { model.activityLog.delete(pendingDeletion) }
                    pendingDeletion = nil
                }
                Button(L10n.t("Cancel·lar", "Cancelar", "Cancel"), role: .cancel) { pendingDeletion = nil }
            } message: {
                Text(L10n.t(
                    "S’eliminaran de manera irreversible les dades d’aquesta sessió desades a Glycosport. L’activitat original de Garmin no s’eliminarà.",
                    "Se eliminarán de forma irreversible los datos de esta sesión guardados en Glycosport. La actividad original de Garmin no se eliminará.",
                    "The data saved for this session in Glycosport will be permanently deleted. The original Garmin activity will not be deleted."
                ))
            }
            .alert(
                L10n.t("Sessions de més de tres mesos", "Sesiones de más de tres meses", "Sessions older than three months"),
                isPresented: $showsThreeMonthCleanup
            ) {
                Button(L10n.t("Eliminar definitivament", "Eliminar definitivamente", "Delete permanently"), role: .destructive) {
                    model.activityLog.deleteSessionsOlderThanThreeMonths()
                    cleanupKeptCount = 0
                }
                Button(L10n.t("Conservar", "Conservar", "Keep"), role: .cancel) {
                    cleanupKeptCount = model.activityLog.sessionsOlderThanThreeMonths().count
                }
            } message: {
                Text(L10n.t(
                    "Hi ha \(model.activityLog.sessionsOlderThanThreeMonths().count) sessions de més de tres mesos. Si vols conservar-ne la informació, exporta-la abans des de Configuració. Només s’eliminaran si ho confirmes; les activitats originals de Garmin no es modificaran.",
                    "Hay \(model.activityLog.sessionsOlderThanThreeMonths().count) sesiones de más de tres meses. Si quieres conservar su información, expórtala antes desde Configuración. Solo se eliminarán si lo confirmas; las actividades originales de Garmin no se modificarán.",
                    "There are \(model.activityLog.sessionsOlderThanThreeMonths().count) sessions older than three months. Export them from Settings first if you want to keep the information. They will be deleted only if you confirm; the original Garmin activities are unchanged."
                ))
            }
            .onChange(of: model.activityLog.summaries.count) { _, _ in
                visibleSessionCount = max(10, min(visibleSessionCount, remainingSessions.count))
            }
            .task {
                showsThreeMonthCleanup = model.activityLog.sessionsOlderThanThreeMonths().count > cleanupKeptCount
                await model.reconcileSessionsFromCareLinkIfNeeded()
            }
            .onChange(of: model.careLinkSession.status) { _, status in
                guard status == .connected else { return }
                Task { await model.reconcileSessionsFromCareLinkIfNeeded() }
            }
        }
    }
}

private struct SessionDetailView: View {
    @EnvironmentObject private var model: AppModel
    let summary: ActivitySummary
    let samples: [GarminActivitySample]
    let sessionGlucose: [StoredGlucoseSample]
    let postExerciseGlucose: [StoredGlucoseSample]
    @State private var sessionName = ""
    @State private var interventionKind: SessionIntervention.Kind?
    @State private var pendingInterventionDeletion: SessionIntervention?
    @State private var isHRVExpanded = false

    private var currentSummary: ActivitySummary {
        model.activityLog.summaries.first {
            abs($0.startedAt.timeIntervalSince(summary.startedAt)) < 1
        } ?? summary
    }

    private var currentGlucose: [StoredGlucoseSample] {
        let values = model.activityLog.glucoseDuring(currentSummary)
        return values.isEmpty ? sessionGlucose : values
    }

    private var currentPostExerciseGlucose: [StoredGlucoseSample] {
        let values = model.activityLog.glucoseAfter(currentSummary)
        return values.isEmpty ? postExerciseGlucose : values
    }

    private var displayedName: String {
        let normalized = sessionName.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? currentSummary.activityName : normalized
    }

    private var currentInterventions: [SessionIntervention] {
        model.activityLog.interventions(for: currentSummary)
    }

    var body: some View {
        List {
            Section {
                SessionHero(
                    summary: currentSummary,
                    samples: samples,
                    title: currentSummary.garminActivityName,
                    subtitle: currentSummary.startedAt.formatted(.app(date: .abbreviated, time: .shortened))
                )
                .listRowInsets(EdgeInsets())
            }
            Section {
                LabeledContent(L10n.t("Tipus", "Tipo", "Type"), value: currentSummary.garminActivityName)
                LabeledContent(L10n.t("Classificació", "Clasificación", "Classification"), value: currentSummary.classification.title)
                LabeledContent(
                    L10n.t("Data i hora inicial", "Fecha y hora inicial", "Start date and time"),
                    value: currentSummary.startedAt.formatted(.app(date: .abbreviated, time: .shortened))
                )
                LabeledContent(
                    L10n.t("Data i hora final", "Fecha y hora final", "End date and time"),
                    value: model.activityLog.endDate(for: currentSummary).formatted(.app(date: .abbreviated, time: .shortened))
                )
                LabeledContent(L10n.t("Durada", "Duración", "Duration"), value: "\(currentSummary.durationMinutes) min")
            }
            // Only sessions with HRV imported before FIT import moved to the MCP server.
            if [currentSummary.previousNightHRV, currentSummary.initialHRV, currentSummary.finalHRV, currentSummary.averageHRV].contains(where: { $0 != nil }) {
            Section {
                DisclosureGroup(isExpanded: $isHRVExpanded) {
                    hrvRow(L10n.t("Nit anterior", "Noche anterior", "Previous night"), currentSummary.previousNightHRV)
                    hrvRow(L10n.t("Inici", "Inicio", "Start"), currentSummary.initialHRV)
                    hrvRow(L10n.t("Final", "Final", "End"), currentSummary.finalHRV)
                    hrvRow(L10n.t("Mitjana", "Media", "Average"), currentSummary.averageHRV)

                    Text(L10n.t(
                        "L’HRV mesurada amb RMSSD reflecteix la variació entre batecs i aporta una finestra sobre la resposta del sistema nerviós autònom. En l’esport amb diabetis, seguir-ne la tendència respecte del teu nivell habitual pot ajudar a contextualitzar la recuperació, l’estrès fisiològic i la resposta a la càrrega d’entrenament. Té més valor quan s’interpreta juntament amb la glucosa, el descans i la intensitat de l’exercici.",
                        "La HRV medida mediante RMSSD refleja la variación entre latidos y aporta una ventana sobre la respuesta del sistema nervioso autónomo. En el deporte con diabetes, seguir su tendencia respecto a tu nivel habitual puede ayudar a contextualizar la recuperación, el estrés fisiológico y la respuesta a la carga de entrenamiento. Tiene más valor cuando se interpreta junto con la glucosa, el descanso y la intensidad del ejercicio.",
                        "HRV measured using RMSSD reflects beat-to-beat variation and offers a window into the autonomic nervous system response. In sport with diabetes, following its trend against your usual baseline can help contextualize recovery, physiological stress and the response to training load. It is most useful when interpreted alongside glucose, rest and exercise intensity."
                    ))
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)

                    Label {
                        Text(L10n.t(
                            "Valors només informatius. No serveixen per diagnosticar ni per prendre decisions mèdiques, terapèutiques o sobre dosis d’insulina.",
                            "Valores únicamente informativos. No sirven para diagnosticar ni para tomar decisiones médicas, terapéuticas o sobre dosis de insulina.",
                            "Informational values only. They must not be used for diagnosis or to make medical, treatment or insulin-dosing decisions."
                        ))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .font(.plex(.footnote, .semibold))
                    .foregroundStyle(.orange)
                } label: {
                    Label(
                        L10n.t("Variabilitat cardíaca (RMSSD/HRV)", "Variabilidad cardíaca (RMSSD/HRV)", "Heart-rate variability (RMSSD/HRV)"),
                        systemImage: "waveform.path.ecg"
                    )
                    .font(.plex(.headline))
                }
            }
            }
            Section(L10n.t("Nom de la sessió", "Nombre de la sesión", "Session name")) {
                TextField(
                    L10n.t("Nom personalitzat", "Nombre personalizado", "Custom name"),
                    text: $sessionName
                )
                Button(L10n.t("Desar nom", "Guardar nombre", "Save name")) {
                    model.activityLog.rename(currentSummary, to: sessionName)
                }
                .disabled(sessionName.trimmingCharacters(in: .whitespacesAndNewlines) == (currentSummary.customName ?? ""))
            }
            Section(L10n.t("CH i insulina", "CH e insulina", "Carbohydrates and insulin")) {
                HStack(spacing: 12) {
                    interventionButton(.carbohydrates, icon: "fork.knife")
                    interventionButton(.insulin, icon: "syringe")
                }
                .buttonStyle(.bordered)

                if currentInterventions.isEmpty {
                    Text(L10n.t(
                        "Encara no s’ha registrat cap ingesta ni administració d’insulina.",
                        "Todavía no se ha registrado ninguna ingesta ni administración de insulina.",
                        "No carbohydrate intake or insulin administration has been logged yet."
                    ))
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)
                } else {
                    ForEach(currentInterventions) { intervention in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Label(
                                    intervention.kind.shortTitle,
                                    systemImage: intervention.kind == .carbohydrates ? "fork.knife" : "syringe"
                                )
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(interventionAmount(intervention))
                                    Text(intervention.timestamp.formatted(.app(date: .omitted, time: .shortened)))
                                        .font(.plex(.caption))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if let response = InterventionAnalyzer.glucoseResponse(
                                to: intervention,
                                glucose: currentGlucose + currentPostExerciseGlucose
                            ) {
                                Text(glucoseResponseText(response))
                                    .font(.plex(.caption))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                pendingInterventionDeletion = intervention
                            } label: {
                                Label(L10n.t("Eliminar", "Eliminar", "Delete"), systemImage: "trash")
                            }
                        }
                    }
                }

                Text(L10n.t(
                    "Registra només el que ja has ingerit o administrat. Glycosport no calcula ni recomana dosis.",
                    "Registra únicamente lo que ya hayas ingerido o administrado. Glycosport no calcula ni recomienda dosis.",
                    "Only log what you have already consumed or administered. Glycosport does not calculate or recommend doses."
                ))
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
            }
            if currentGlucose.isEmpty {
                Section {
                    Label(
                        L10n.t(
                            "Historial de glucosa CareLink no disponible per a aquesta sessió.",
                            "Historial de glucosa CareLink no disponible para esta sesión.",
                            "CareLink glucose history is not available for this session."
                        ),
                        systemImage: "drop.triangle"
                    )
                    .foregroundStyle(.orange)
                    if let requested = model.careLinkHistoryRequestedRange {
                        Text(L10n.t(
                            "Període demanat: \(requested.lowerBound.formatted(.app(date: .abbreviated, time: .shortened))) – \(requested.upperBound.formatted(.app(date: .abbreviated, time: .shortened))).",
                            "Periodo solicitado: \(requested.lowerBound.formatted(.app(date: .abbreviated, time: .shortened))) – \(requested.upperBound.formatted(.app(date: .abbreviated, time: .shortened))).",
                            "Requested period: \(requested.lowerBound.formatted(.app(date: .abbreviated, time: .shortened))) – \(requested.upperBound.formatted(.app(date: .abbreviated, time: .shortened)))."
                        ))
                        .font(.plex(.footnote))
                        .foregroundStyle(.secondary)
                    }
                    if let range = model.careLinkHistoryRange {
                        Text(L10n.t(
                            "CareLink ha retornat \(model.careLinkHistoryCount) lectures entre \(range.lowerBound.formatted(.app(date: .abbreviated, time: .shortened))) i \(range.upperBound.formatted(.app(date: .abbreviated, time: .shortened))).",
                            "CareLink ha devuelto \(model.careLinkHistoryCount) lecturas entre \(range.lowerBound.formatted(.app(date: .abbreviated, time: .shortened))) y \(range.upperBound.formatted(.app(date: .abbreviated, time: .shortened))).",
                            "CareLink returned \(model.careLinkHistoryCount) readings between \(range.lowerBound.formatted(.app(date: .abbreviated, time: .shortened))) and \(range.upperBound.formatted(.app(date: .abbreviated, time: .shortened)))."
                        ))
                        .font(.plex(.footnote))
                        .foregroundStyle(.secondary)
                    }
                    if model.careLinkSession.status == .connected {
                        Button(L10n.t(
                            "Tornar a recuperar de CareLink",
                            "Volver a recuperar de CareLink",
                            "Retry from CareLink"
                        )) {
                            Task { await model.reconcileSessionFromCareLink(currentSummary) }
                        }
                        .disabled(model.careLinkHistoryIsLoading)
                    }
                    if model.careLinkHistoryIsLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(L10n.t(
                                "Recuperant i desant la glucosa…",
                                "Recuperando y guardando la glucosa…",
                                "Recovering and saving glucose…"
                            ))
                        }
                    } else if let message = model.careLinkHistoryMessage {
                        Text(message)
                            .font(.plex(.footnote))
                            .foregroundStyle(model.careLinkHistoryCount > 0 ? .green : .orange)
                    }
                }
            }
            NormalizedActivityChart(
                title: L10n.t("Relació exercici–glucosa", "Relación ejercicio–glucosa", "Exercise–glucose relationship"),
                samples: samples,
                glucose: currentGlucose,
                interventions: currentInterventions
            )
            SessionCurvesSection(
                samples: samples,
                glucose: currentGlucose,
                postExerciseGlucose: currentPostExerciseGlucose,
                interventions: currentInterventions
            )
            Section(L10n.t("Resum", "Resumen", "Summary")) {
                if let value = currentSummary.averageGlucose { LabeledContent(L10n.t("Glucosa mitjana", "Glucosa media", "Average glucose"), value: "\(value) mg/dL") }
                if let value = currentSummary.glucoseChange { LabeledContent(L10n.t("Variació", "Variación", "Change"), value: String(format: "%+d mg/dL", value)) }
                if let value = currentSummary.averageHeartRate { LabeledContent(L10n.t("Pols mitjà", "Pulso medio", "Average heart rate"), value: "\(value) bpm") }
                if let value = currentSummary.averageTemperature { LabeledContent(L10n.t("Temperatura", "Temperatura", "Temperature"), value: String(format: "%.1f °C", value)) }
            }
        }
        .glycosportScreen()
        // The photo sits right under the title bar, without the first section's gap.
        .contentMargins(.top, 4, for: .scrollContent)
        .navigationTitle(displayedName)
        .onAppear { sessionName = currentSummary.customName ?? "" }
        .sheet(item: $interventionKind) { kind in
            InterventionEntrySheet(
                kind: kind,
                sessionStart: currentSummary.startedAt,
                sessionEnd: model.activityLog.endDate(for: currentSummary)
            ) { timestamp, amount in
                model.activityLog.addIntervention(
                    to: currentSummary,
                    at: timestamp,
                    kind: kind,
                    amount: amount
                )
            }
        }
        .alert(
            L10n.t("Eliminar aquest registre?", "¿Eliminar este registro?", "Delete this entry?"),
            isPresented: Binding(
                get: { pendingInterventionDeletion != nil },
                set: { if !$0 { pendingInterventionDeletion = nil } }
            )
        ) {
            Button(L10n.t("Eliminar", "Eliminar", "Delete"), role: .destructive) {
                if let pendingInterventionDeletion {
                    model.activityLog.deleteIntervention(pendingInterventionDeletion)
                    let deleted = pendingInterventionDeletion
                    Task { await model.health.remove(deleted) }
                }
                pendingInterventionDeletion = nil
            }
            Button(L10n.t("Cancel·lar", "Cancelar", "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.t(
                "S’eliminarà definitivament aquesta anotació de Glycosport.",
                "Esta anotación se eliminará definitivamente de Glycosport.",
                "This entry will be permanently deleted from Glycosport."
            ))
        }
    }

    @ViewBuilder
    private func hrvRow(_ label: String, _ value: Double?) -> some View {
        LabeledContent(
            label,
            value: value.map { String(format: "%.0f ms", $0) }
                ?? L10n.t("No disponible", "No disponible", "Unavailable")
        )
    }

    private func interventionButton(_ kind: SessionIntervention.Kind, icon: String) -> some View {
        Button { interventionKind = kind } label: {
            Label(kind.shortTitle, systemImage: icon)
                .frame(maxWidth: .infinity, minHeight: 32)
        }
        .accessibilityHint(L10n.t("Afegeix una anotació a la sessió", "Añade una anotación a la sesión", "Adds an entry to the session"))
    }

    private func interventionAmount(_ intervention: SessionIntervention) -> String {
        let decimals = intervention.kind == .carbohydrates ? 0 : 1
        return String(format: "%.*f %@", decimals, intervention.amount, intervention.kind.unit)
    }

    private func glucoseResponseText(_ response: InterventionGlucoseResponse) -> String {
        let values = [15, 30, 60].compactMap { minutes -> String? in
            response.change(after: minutes).map { "\(minutes)′ \($0 >= 0 ? "+" : "")\($0)" }
        }
        let prefix = L10n.t("Canvi de glucosa", "Cambio de glucosa", "Glucose change")
        return values.isEmpty ? "\(prefix): —" : "\(prefix): " + values.joined(separator: " · ") + " mg/dL"
    }
}

private struct InterventionEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    let kind: SessionIntervention.Kind
    let sessionStart: Date
    let sessionEnd: Date
    let onSave: (Date, Double) -> Void
    @State private var timestamp: Date
    @State private var amount: Double

    init(
        kind: SessionIntervention.Kind,
        sessionStart: Date,
        sessionEnd: Date,
        onSave: @escaping (Date, Double) -> Void
    ) {
        let effectiveEnd = max(sessionEnd, sessionStart.addingTimeInterval(60))
        self.kind = kind
        self.sessionStart = sessionStart
        self.sessionEnd = effectiveEnd
        self.onSave = onSave
        _timestamp = State(initialValue: max(sessionStart, min(Date(), effectiveEnd)))
        _amount = State(initialValue: kind == .carbohydrates ? 10 : 1)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(kind.title) {
                    Stepper(value: $amount, in: amountRange, step: amountStep) {
                        LabeledContent(
                            L10n.t("Quantitat", "Cantidad", "Amount"),
                            value: formattedAmount
                        )
                    }
                    DatePicker(
                        L10n.t("Hora", "Hora", "Time"),
                        selection: $timestamp,
                        in: sessionStart...sessionEnd,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                }
                Section {
                    Text(L10n.t(
                        "Aquesta és una anotació del que ja ha succeït; no és una recomanació terapèutica.",
                        "Esta es una anotación de lo que ya ha sucedido; no es una recomendación terapéutica.",
                        "This records what has already happened; it is not therapeutic advice."
                    ))
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)
                }
            }
            .glycosportScreen()
            .navigationTitle(kind.shortTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("Cancel·lar", "Cancelar", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.t("Desar", "Guardar", "Save")) {
                        onSave(timestamp, amount)
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }

    private var amountRange: ClosedRange<Double> {
        kind == .carbohydrates ? 1...200 : 0.1...50
    }
    private var amountStep: Double { kind == .carbohydrates ? 1 : 0.1 }
    private var formattedAmount: String {
        String(format: kind == .carbohydrates ? "%.0f %@" : "%.1f %@", amount, kind.unit)
    }
}

private enum SessionChartPalette {
    static let glucose = adaptive(
        light: UIColor(red: 0.00, green: 0.45, blue: 0.70, alpha: 1),
        dark: UIColor(red: 0.34, green: 0.71, blue: 0.91, alpha: 1)
    )
    static let intensity = adaptive(
        light: UIColor(red: 0.66, green: 0.36, blue: 0.00, alpha: 1),
        dark: UIColor(red: 0.94, green: 0.89, blue: 0.26, alpha: 1)
    )
    static let elevation = adaptive(
        light: UIColor(red: 0.00, green: 0.48, blue: 0.37, alpha: 1),
        dark: UIColor(red: 0.25, green: 0.84, blue: 0.63, alpha: 1)
    )
    static let heartRate = adaptive(
        light: UIColor(red: 0.65, green: 0.12, blue: 0.45, alpha: 1),
        dark: UIColor(red: 1.00, green: 0.48, blue: 0.78, alpha: 1)
    )
    // Vermilion and violet: apart from every line (blue, yellow, green, pink)
    // and from each other; icon, label and dash also tell them apart.
    static let carbohydrates = adaptive(
        light: UIColor(red: 0.76, green: 0.25, blue: 0.05, alpha: 1),   // #C2410C
        dark: UIColor(red: 1.00, green: 0.42, blue: 0.24, alpha: 1)     // #FF6B3D
    )
    static let insulin = adaptive(
        light: UIColor(red: 0.43, green: 0.16, blue: 0.85, alpha: 1),   // #6D28D9
        dark: UIColor(red: 0.69, green: 0.55, blue: 1.00, alpha: 1)     // #B08CFF
    )

    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light })
    }
}

private struct SessionCurvesSection: View {
    let samples: [GarminActivitySample]
    let glucose: [StoredGlucoseSample]
    let postExerciseGlucose: [StoredGlucoseSample]
    let interventions: [SessionIntervention]
    private var heartRate: [GarminActivitySample] { samples.filter { $0.heartRate != nil } }
    private var intensity: [GarminActivitySample] { samples.filter { $0.heartRateZone != nil || $0.power != nil } }
    private var elevation: [GarminActivitySample] { samples.filter { $0.altitude != nil || $0.totalAscent != nil } }
    private var sessionStart: Date? { samples.first.map { $0.startTimestamp ?? $0.timestamp } }
    private var sessionEnd: Date? { samples.last?.timestamp }
    // The real session length fills the width; longer than 2 h scrolls.
    private var timelineDomain: ClosedRange<Date>? {
        guard let start = sessionStart, let end = sessionEnd else { return nil }
        let lastEntry = interventions.map(\.timestamp).max() ?? end
        return start...max(end, lastEntry, start.addingTimeInterval(5 * 60))
    }
    /// Short sessions get 5- or 15-minute ticks instead of a lone 30-minute one.
    private var minuteStride: Int {
        guard let domain = timelineDomain else { return 30 }
        let minutes = domain.upperBound.timeIntervalSince(domain.lowerBound) / 60
        return minutes <= 30 ? 5 : (minutes <= 75 ? 15 : 30)
    }
    private var visibleDuration: TimeInterval {
        guard let domain = timelineDomain else { return 60 * 60 }
        return min(domain.upperBound.timeIntervalSince(domain.lowerBound), 2 * 60 * 60)
    }

    var body: some View {
        if glucose.count >= 2 || heartRate.count >= 2 || intensity.count >= 2 || elevation.count >= 2 {
            Section(L10n.t("Corbes de la sessió", "Curvas de la sesión", "Session curves")) {
                if glucose.count >= 2 {
                    glucoseCurve
                    postExerciseGlucoseCurve
                }
                if intensity.count >= 2 {
                    curve(title: L10n.t("Intensitat de l’exercici", "Intensidad del ejercicio", "Exercise intensity"), unit: L10n.t("zona", "zona", "zone"), color: SessionChartPalette.intensity, dash: [], samples: intensity) {
                        $0.heartRateZone.map(Double.init) ?? $0.power.map { Double($0) / 100 }
                    }
                }
                if elevation.count >= 2 {
                    curve(title: L10n.t("Desnivell", "Desnivel", "Elevation"), unit: "m", color: SessionChartPalette.elevation, dash: [8, 4], samples: elevation) { $0.totalAscent ?? $0.altitude }
                }
                if heartRate.count >= 2 {
                    curve(title: L10n.t("Pols", "Pulso", "Heart rate"), unit: "bpm", color: SessionChartPalette.heartRate, dash: [2, 3], samples: heartRate) { Double($0.heartRate!) }
                }
            }
        } else {
            Section(L10n.t("Corbes de la sessió", "Curvas de la sesión", "Session curves")) {
                Text(L10n.t("Encara no hi ha prou mostres per dibuixar les corbes.", "Todavía no hay suficientes muestras para dibujar las curvas.", "There are not enough samples to draw the curves yet."))
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var postExerciseGlucoseCurve: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("Glucosa: hora posterior", "Glucosa: hora posterior", "Glucose: following hour"))
                .font(.plex(.headline))
            if let end = sessionEnd, !postExerciseGlucose.isEmpty {
                Chart(postExerciseGlucose) { sample in
                    LineMark(
                        x: .value(L10n.t("Minuts després", "Minutos después", "Minutes after"), sample.timestamp.timeIntervalSince(end) / 60),
                        y: .value("mg/dL", sample.glucose)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(SessionChartPalette.glucose)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
                .chartXScale(domain: 0...60)
                .frame(height: 130)
                ChartTimeFooter(start: end, end: end.addingTimeInterval(60 * 60))
            } else {
                Text(L10n.t(
                    "Encara no hi ha lectures guardades durant l’hora posterior.",
                    "Todavía no hay lecturas guardadas durante la hora posterior.",
                    "No readings have been saved during the following hour yet."
                ))
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var glucoseCurve: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("Glucosa", "Glucosa", "Glucose")).font(.plex(.headline))
            if let timelineDomain {
                Chart(glucose) { sample in
                    LineMark(
                        x: .value(L10n.t("Hora", "Hora", "Time"), sample.timestamp),
                        y: .value("mg/dL", sample.glucose)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(SessionChartPalette.glucose)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    ForEach(interventions) { intervention in
                        interventionRule(intervention)
                    }
                }
                .chartYScale(domain: 40...glucoseUpperLimit)
                .chartXScale(domain: timelineDomain)
                .chartScrollableAxes(.horizontal)
                .chartXVisibleDomain(length: visibleDuration)
                .chartXAxis { timelineAxisMarks }
                .frame(height: 150)
                .accessibilityLabel(L10n.t("Glucosa durant la sessió", "Glucosa durante la sesión", "Glucose during the session"))
                ChartTimeFooter(start: sessionStart, end: sessionEnd)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func curve(
        title: String,
        unit: String,
        color: Color,
        dash: [CGFloat],
        samples: [GarminActivitySample],
        value: @escaping (GarminActivitySample) -> Double?
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.plex(.headline))
            if let timelineDomain {
                Chart(samples) { sample in
                    if let point = value(sample) {
                        LineMark(
                            x: .value(L10n.t("Hora", "Hora", "Time"), sample.timestamp),
                            y: .value(unit, point)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round, dash: dash))
                    }
                }
                .chartXScale(domain: timelineDomain)
                .chartScrollableAxes(.horizontal)
                .chartXVisibleDomain(length: visibleDuration)
                .chartXAxis { timelineAxisMarks }
                .frame(height: 130)
                .accessibilityLabel("\(title), \(unit)")
                ChartTimeFooter(start: sessionStart, end: sessionEnd)
            }
        }
        .padding(.vertical, 4)
    }

    /// Fixed floor so entry icons always sit at the base of the glucose curve.
    private var glucoseUpperLimit: Double {
        max(200, Double((glucose.map(\.glucose).max() ?? 180) + 20))
    }

    @ChartContentBuilder
    private func interventionRule(_ intervention: SessionIntervention) -> some ChartContent {
        RuleMark(x: .value(L10n.t("Esdeveniment", "Evento", "Event"), intervention.timestamp))
            .foregroundStyle(intervention.kind == .carbohydrates
                ? SessionChartPalette.carbohydrates
                : SessionChartPalette.insulin)
            .lineStyle(StrokeStyle(
                lineWidth: 2,
                dash: intervention.kind == .carbohydrates ? [6, 3] : [2, 3]
            ))
        PointMark(
            x: .value(L10n.t("Esdeveniment", "Evento", "Event"), intervention.timestamp),
            y: .value("mg/dL", 40 + (glucoseUpperLimit - 40) * 0.06)
        )
        .symbol { InterventionBadge(kind: intervention.kind) }
        .accessibilityLabel(intervention.kind.title)
    }

    @AxisContentBuilder
    private var timelineAxisMarks: some AxisContent {
        if let domain = timelineDomain,
           domain.upperBound.timeIntervalSince(domain.lowerBound) > 2 * 60 * 60 {
            AxisMarks(values: .stride(by: .hour, count: 1)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute()).font(.plex(.caption2))
            }
        } else {
            AxisMarks(values: .stride(by: .minute, count: minuteStride)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute()).font(.plex(.caption2))
            }
        }
    }
}

private struct NormalizedActivityChart: View {
    @AppStorage(GlucoseRange.lowKey) private var targetLow = GlucoseRange.defaultLow
    @AppStorage(GlucoseRange.highKey) private var targetHigh = GlucoseRange.defaultHigh
    struct Point: Identifiable {
        let timestamp: Date
        let value: Double
        let metric: String
        let color: Color
        let dash: [CGFloat]
        var id: String { "\(metric)-\(timestamp.timeIntervalSince1970)" }
    }

    let title: String
    let samples: [GarminActivitySample]
    let glucose: [StoredGlucoseSample]
    let interventions: [SessionIntervention]
    private var sessionStart: Date? { samples.first.map { $0.startTimestamp ?? $0.timestamp } }
    private var sessionEnd: Date? { samples.last?.timestamp }
    // The real session length fills the width; longer than 2 h scrolls.
    private var timelineDomain: ClosedRange<Date>? {
        guard let start = sessionStart, let end = sessionEnd else { return nil }
        let lastEntry = interventions.map(\.timestamp).max() ?? end
        return start...max(end, lastEntry, start.addingTimeInterval(5 * 60))
    }
    /// Short sessions get 5- or 15-minute ticks instead of a lone 30-minute one.
    private var minuteStride: Int {
        guard let domain = timelineDomain else { return 30 }
        let minutes = domain.upperBound.timeIntervalSince(domain.lowerBound) / 60
        return minutes <= 30 ? 5 : (minutes <= 75 ? 15 : 30)
    }
    private var visibleDuration: TimeInterval {
        guard let domain = timelineDomain else { return 60 * 60 }
        return min(domain.upperBound.timeIntervalSince(domain.lowerBound), 2 * 60 * 60)
    }

    private var otherPoints: [Point] {
        series(L10n.t("Intensitat", "Intensidad", "Intensity"), color: SessionChartPalette.intensity, dash: [], values: samples.compactMap { sample in
            (sample.heartRateZone.map(Double.init) ?? sample.power.map(Double.init)).map { (sample, $0) }
        }) +
        series(L10n.t("Desnivell", "Desnivel", "Elevation"), color: SessionChartPalette.elevation, dash: [8, 4], values: samples.compactMap { sample in
            (sample.totalAscent ?? sample.altitude).map { (sample, $0) }
        }) +
        series(L10n.t("Pols", "Pulso", "Heart rate"), color: SessionChartPalette.heartRate, dash: [2, 3], values: samples.compactMap { sample in sample.heartRate.map { (sample, Double($0)) } })
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.plex(.headline))
                Text(L10n.t(
                    "L’eix vertical i l’alçada de la línia blava representen la glucosa real en mg/dL. Intensitat, desnivell i pols estan normalitzats només per comparar quan canvien.",
                    "El eje vertical y la altura de la línea azul representan la glucosa real en mg/dL. Intensidad, desnivel y pulso están normalizados solo para comparar cuándo cambian.",
                    "The vertical axis and blue-line height show actual glucose in mg/dL. Intensity, elevation and heart rate are normalized only to compare when they change."
                ))
                    .font(.plex(.caption)).foregroundStyle(.secondary)
                if otherPoints.isEmpty && glucoseSeries.isEmpty {
                    Text(L10n.t("No hi ha prou dades.", "No hay suficientes datos.", "Not enough data."))
                        .foregroundStyle(.secondary)
                } else {
                    Chart {
                        if let domain = timelineDomain {
                            RectangleMark(
                                xStart: .value("start", domain.lowerBound),
                                xEnd: .value("end", domain.upperBound),
                                yStart: .value("low", targetLow),
                                yEnd: .value("high", targetHigh)
                            )
                            .foregroundStyle(Color.green.opacity(0.12))
                        }
                        ForEach(otherPoints) { point in
                            LineMark(
                                x: .value(L10n.t("Hora", "Hora", "Time"), point.timestamp),
                                y: .value("mg/dL", 40 + point.value * (chartUpperLimit - 40)),
                                series: .value("metric", point.metric)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(point.color)
                            .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round, dash: point.dash))
                        }
                        ForEach(glucoseSeries) { point in
                            LineMark(
                                x: .value(L10n.t("Hora", "Hora", "Time"), point.timestamp),
                                y: .value("mg/dL", point.value),
                                series: .value("metric", point.metric)
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(SessionChartPalette.glucose)
                            .lineStyle(StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        }
                        ForEach(interventions) { intervention in
                            RuleMark(x: .value(L10n.t("Esdeveniment", "Evento", "Event"), intervention.timestamp))
                                .foregroundStyle(intervention.kind == .carbohydrates
                                    ? SessionChartPalette.carbohydrates
                                    : SessionChartPalette.insulin)
                                .lineStyle(StrokeStyle(
                                    lineWidth: 2,
                                    dash: intervention.kind == .carbohydrates ? [6, 3] : [2, 3]
                                ))
                                .annotation(position: .top, spacing: 2) {
                                    Text(eventLabel(intervention))
                                        .font(.plex(.caption2, .semibold))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 2)
                                        .background(.regularMaterial, in: Capsule())
                                }
                            // The moment of the entry, marked at the base with its icon.
                            PointMark(
                                x: .value(L10n.t("Esdeveniment", "Evento", "Event"), intervention.timestamp),
                                y: .value("mg/dL", 40 + (chartUpperLimit - 40) * 0.05)
                            )
                            .symbol { InterventionBadge(kind: intervention.kind) }
                            .accessibilityLabel(eventLabel(intervention))
                        }
                    }
                    .chartYScale(domain: 40...chartUpperLimit)
                    .chartYAxis {
                        AxisMarks(values: yAxisValues) { value in
                            AxisGridLine()
                            AxisTick()
                            AxisValueLabel {
                                if let number = value.as(Int.self) { Text("\(number)").font(.plex(.caption2)) }
                            }
                        }
                    }
                    .chartXScale(domain: timelineDomain ?? Date()...Date())
                    .chartScrollableAxes(.horizontal)
                    .chartXVisibleDomain(length: visibleDuration)
                    .chartXAxis { timelineAxisMarks }
                    .frame(height: 230)
                    .accessibilityLabel(title)
                    if let domain = timelineDomain,
                       domain.upperBound.timeIntervalSince(domain.lowerBound) > 2 * 60 * 60 {
                        Label(
                            L10n.t("Llisca horitzontalment per recórrer tota l’activitat.", "Desliza horizontalmente para recorrer toda la actividad.", "Swipe horizontally to explore the full activity."),
                            systemImage: "arrow.left.and.right"
                        )
                        .font(.plex(.caption))
                        .foregroundStyle(.secondary)
                    }
                    legend
                    if !interventions.isEmpty {
                        interventionLegend
                    }
                    ChartTimeFooter(start: sessionStart, end: sessionEnd)
                    TemporaryTargetFooter(samples: samples)
                }
            }
        }
    }

    private func series(_ name: String, color: Color, dash: [CGFloat], values: [(GarminActivitySample, Double)]) -> [Point] {
        guard values.count >= 2,
              let minimum = values.map(\.1).min(),
              let maximum = values.map(\.1).max() else { return [] }
        let range = maximum - minimum
        return values.map { sample, value in
            Point(
                timestamp: sample.timestamp,
                value: range > 0 ? (value - minimum) / range : 0.5,
                metric: name,
                color: color,
                dash: dash
            )
        }
    }

    /// A fixed glucose domain prevents a small variation within one session
    /// from being stretched across the whole height of the comparison chart.
    private var glucoseSeries: [Point] {
        guard let start = sessionStart, let end = sessionEnd else { return [] }
        return glucose.compactMap { sample in
            guard sample.timestamp >= start, sample.timestamp <= end else { return nil }
            return Point(
                timestamp: sample.timestamp,
                value: Double(sample.glucose),
                metric: L10n.t("Glucosa", "Glucosa", "Glucose"),
                color: SessionChartPalette.glucose,
                dash: []
            )
        }
    }

    private var chartUpperLimit: Double {
        let maximum = glucose.map(\.glucose).max() ?? 250
        if maximum > 300 { return 450 }
        if maximum > 250 { return 300 }
        return 250
    }

    private var yAxisValues: [Int] {
        switch Int(chartUpperLimit) {
        case 450: [40, 70, 100, 180, 300, 450]
        case 300: [40, 70, 100, 180, 250, 300]
        default: [40, 70, 100, 180, 250]
        }
    }

    private var legend: some View {
        HStack(spacing: 10) {
            legendItem(L10n.t("Glucosa", "Glucosa", "Glucose"), color: SessionChartPalette.glucose, lineWidth: 3.5, dash: [])
            legendItem(L10n.t("Intensitat", "Intensidad", "Intensity"), color: SessionChartPalette.intensity, lineWidth: 2.2, dash: [])
            legendItem(L10n.t("Desnivell", "Desnivel", "Elevation"), color: SessionChartPalette.elevation, lineWidth: 2.2, dash: [8, 4])
            legendItem(L10n.t("Pols", "Pulso", "Heart rate"), color: SessionChartPalette.heartRate, lineWidth: 2.2, dash: [2, 3])
        }
        .font(.plex(.caption2))
        .minimumScaleFactor(0.7)
    }

    private var interventionLegend: some View {
        HStack(spacing: 12) {
            Label("CH", systemImage: "fork.knife")
                .foregroundStyle(SessionChartPalette.carbohydrates)
            Label(L10n.t("Insulina", "Insulina", "Insulin"), systemImage: "syringe")
                .foregroundStyle(SessionChartPalette.insulin)
        }
        .font(.plex(.caption2))
        .accessibilityElement(children: .combine)
    }

    private func eventLabel(_ intervention: SessionIntervention) -> String {
        let decimals = intervention.kind == .carbohydrates ? 0 : 1
        return intervention.kind.shortTitle + " " +
            String(format: "%.*f %@", decimals, intervention.amount, intervention.kind.unit)
    }

    private func legendItem(_ title: String, color: Color, lineWidth: CGFloat, dash: [CGFloat]) -> some View {
        HStack(spacing: 3) {
            Canvas { context, size in
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: dash)
                )
            }
            .frame(width: 16, height: 8)
            Text(title).lineLimit(1)
        }
    }

    @AxisContentBuilder
    private var timelineAxisMarks: some AxisContent {
        if let domain = timelineDomain,
           domain.upperBound.timeIntervalSince(domain.lowerBound) > 2 * 60 * 60 {
            AxisMarks(values: .stride(by: .hour, count: 1)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute()).font(.plex(.caption2))
            }
        } else {
            AxisMarks(values: .stride(by: .minute, count: minuteStride)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute()).font(.plex(.caption2))
            }
        }
    }
}

private struct ChartTimeFooter: View {
    let start: Date?
    let end: Date?

    var body: some View {
        if let start, let end {
            HStack {
                Label(start.formatted(.app(date: .omitted, time: .shortened)), systemImage: "play.fill")
                Spacer()
                Label(end.formatted(.app(date: .omitted, time: .shortened)), systemImage: "stop.fill")
            }
            .font(.plex(.caption2))
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct TemporaryTargetFooter: View {
    let samples: [GarminActivitySample]

    private var interval: (start: Date, end: Date)? {
        let active = samples.compactMap { sample -> (Date, Date)? in
            guard let remaining = sample.temporaryTargetMinutes, remaining > 0 else { return nil }
            return (sample.timestamp, sample.timestamp.addingTimeInterval(TimeInterval(remaining * 60)))
        }
        guard let start = active.map(\.0).min(), let end = active.map(\.1).max() else { return nil }
        return (start, end)
    }

    var body: some View {
        if let interval {
            Label(
                L10n.t("Objectiu temporal detectat", "Objetivo temporal detectado", "Temporary target detected") +
                ": \(interval.start.formatted(.app(date: .omitted, time: .shortened)))–\(interval.end.formatted(.app(date: .omitted, time: .shortened)))",
                systemImage: "target"
            )
            .font(.plex(.caption))
            .foregroundStyle(.secondary)
        }
    }
}

private struct ComparisonsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selected = Set<Date>()

    private var selectedSummaries: [ActivitySummary] { model.activityLog.summaries.filter { selected.contains($0.startedAt) } }

    var body: some View {
        List {
                Section(L10n.t("Selecciona fins a 3 sessions", "Selecciona hasta 3 sesiones", "Select up to 3 sessions")) {
                    ForEach(model.activityLog.summaries.prefix(30)) { summary in
                        Button {
                            if selected.contains(summary.startedAt) { selected.remove(summary.startedAt) }
                            else if selected.count < 3 { selected.insert(summary.startedAt) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(summary.activityName)
                                    Text(summary.startedAt.formatted(.app(date: .abbreviated, time: .shortened))).font(.plex(.caption)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: selected.contains(summary.startedAt) ? "checkmark.circle.fill" : "circle")
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !selectedSummaries.isEmpty {
                    ForEach(selectedSummaries) { summary in
                        NormalizedActivityChart(
                            title: summary.activityName + " · " + summary.startedAt.formatted(.app(date: .abbreviated, time: .shortened)),
                            samples: model.activityLog.samples(for: summary),
                            glucose: model.activityLog.glucoseDuring(summary),
                            interventions: model.activityLog.interventions(for: summary)
                        )
                    }
                    Section(L10n.t("Comparació resumida", "Comparación resumida", "Summary comparison")) {
                        ForEach(selectedSummaries) { summary in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(summary.activityName).font(.plex(.headline))
                                Text(summary.startedAt.formatted(.app(date: .abbreviated, time: .shortened))).font(.plex(.caption))
                                Text("\(summary.durationMinutes) min · " + (summary.averageGlucose.map { "\($0) mg/dL" } ?? "—"))
                            }
                        }
                    }
                }
            }
        .glycosportScreen()
        .navigationTitle(L10n.t("Comparatives", "Comparativas", "Comparisons"))
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("app.language") private var language = "system"
    @AppStorage("profile.alias") private var profileAlias = ""
    @AppStorage(AppModel.displayUnitKey) private var displayUnit = "auto"
    @AppStorage(GlucoseRange.lowKey) private var targetLow = GlucoseRange.defaultLow
    @AppStorage(GlucoseRange.highKey) private var targetHigh = GlucoseRange.defaultHigh
    @AppStorage(AppModel.garminAutoSendKey) private var garminAutoSend = true
    @State private var importsSessions = false
    @State private var preparingExport = false
    @State private var choosesExportFormat = false
    @State private var exportedFile: ExportedFile?
    @State private var showsCareLinkLogin = false
    @State private var showsCareLinkConnectLogin = false
    @State private var showsCareLinkCredentials = false
    @State private var showsDeleteCareLinkConfirmation = false

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }

    /// Asks for the format, shows a spinner while the file is built, then the share sheet.
    private var exportButton: some View {
        Button { choosesExportFormat = true } label: {
            HStack {
                Text(L10n.t("Exportar sessions", "Exportar sesiones", "Export sessions"))
                Spacer()
                if preparingExport {
                    ProgressView()
                } else {
                    Image(systemName: "square.and.arrow.up").foregroundStyle(.secondary)
                }
            }
        }
        .disabled(preparingExport)
        .confirmationDialog(L10n.t("Format", "Formato", "Format"), isPresented: $choosesExportFormat) {
            Button(L10n.t("JSON complet (es pot tornar a importar)", "JSON completo (se puede volver a importar)", "Full JSON (can be imported again)")) { export(.json) }
            Button("CSV") { export(.csv) }
        }
    }

    private func export(_ format: SessionExportFormat) {
        preparingExport = true
        Task {
            defer { preparingExport = false }
            if let url = try? await writeSessionExport(format, from: model.activityLog) {
                exportedFile = ExportedFile(url: url)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("CareLink") {
                    LabeledContent(L10n.t("Sessió", "Sesión", "Session"), value: model.careLinkSession.status.description)
                    LabeledContent(
                        L10n.t("Connexió", "Conexión", "Connection"),
                        value: model.careLinkSession.usesConnect
                            ? "CareLink Connect"
                            : L10n.t("Web de pacient", "Web de paciente", "Patient website")
                    )
                    if !model.careLinkSession.usesConnect {
                        Button(L10n.t(
                            "Connectar amb CareLink Connect (proves)",
                            "Conectar con CareLink Connect (pruebas)",
                            "Connect with CareLink Connect (testing)"
                        )) {
                            showsCareLinkConnectLogin = true
                        }
                    } else if model.careLinkSession.prefersConnect {
                        Button(L10n.t(
                            "Tornar a la sessió web de pacient",
                            "Volver a la sesión web de paciente",
                            "Go back to the patient web session"
                        )) {
                            model.careLinkSession.setPrefersConnect(false)
                            model.careLinkSession.disconnectConnect()
                        }
                    }
                    Text(L10n.t(
                        "CareLink Connect es renova sol, també en segon pla, sense tornar a demanar la contrasenya. Pot requerir un compte de Care Partner vinculat al pacient. L’historial de 30 dies continua necessitant la sessió web de pacient.",
                        "CareLink Connect se renueva solo, también en segundo plano, sin volver a pedir la contraseña. Puede requerir una cuenta de Care Partner vinculada al paciente. El historial de 30 días sigue necesitando la sesión web de paciente.",
                        "CareLink Connect renews itself, also in the background, without asking for the password again. It may require a Care Partner account linked to the patient. The 30-day history still needs the patient web session."
                    ))
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)
                    LabeledContent(L10n.t("Dades d’identificació", "Datos de identificación", "Sign-in details")) {
                        SavedLoginIndicator(isSaved: model.careLinkSession.hasSavedLogin)
                    }
                    if model.careLinkSession.status != .connected,
                       model.careLinkSession.hasSavedLogin {
                        Button(L10n.t("Connectar CareLink", "Conectar CareLink", "Connect CareLink")) {
                            model.careLinkSession.beginLogin(); showsCareLinkLogin = true
                        }
                    }
                    if model.careLinkSession.status == .connected || model.careLinkSession.hasSavedLogin {
                        DisclosureGroup(L10n.t("Gestionar CareLink", "Gestionar CareLink", "Manage CareLink")) {
                            if model.careLinkSession.status == .connected {
                                Button(
                                    L10n.t("Desconnectar", "Desconectar", "Disconnect"),
                                    role: .destructive
                                ) {
                                    model.careLinkSession.disconnect()
                                }
                            }
                            if model.careLinkSession.hasSavedLogin {
                                Button(L10n.t(
                                    "Modificar dades d’identificació",
                                    "Modificar datos de identificación",
                                    "Edit sign-in details"
                                )) {
                                    showsCareLinkCredentials = true
                                }
                                SwipeToDeleteControl {
                                    showsDeleteCareLinkConfirmation = true
                                }
                            }
                        }
                    }
                    if !model.careLinkSession.hasSavedLogin {
                        Button(L10n.t(
                            "Afegir dades d’identificació",
                            "Añadir datos de identificación",
                            "Add sign-in details"
                        )) {
                            showsCareLinkCredentials = true
                        }
                    }
                    Text(L10n.t(
                        "Opcional. Es protegeixen al Keychain amb Face ID o el codi de l’iPhone i només s’utilitzen per emplenar el web oficial de CareLink quan cal tornar a identificar-se.",
                        "Opcional. Se protegen en el Llavero con Face ID o el código del iPhone y solo se usan para rellenar la web oficial de CareLink cuando hay que volver a identificarse.",
                        "Optional. They are protected in Keychain with Face ID or the iPhone passcode and are only used to fill the official CareLink website when you need to sign in again."
                    ))
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)
                }
                Section("Garmin") {
                    LabeledContent(L10n.t("Estat", "Estado", "Status"), value: model.garminBridge.status.description)
                    if let name = model.garminBridge.deviceName { LabeledContent(L10n.t("Rellotge", "Reloj", "Watch"), value: name) }
                    Button(L10n.t("Aparellar o canviar rellotge", "Emparejar o cambiar reloj", "Pair or change watch")) { model.garminBridge.selectDevice() }
                    Toggle(
                        L10n.t("Enviar cada lectura nova", "Enviar cada lectura nueva", "Send every new reading"),
                        isOn: $garminAutoSend
                    )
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
                            ForEach([5, 10, 15, 30], id: \.self) { value in
                                Text("\(value) min").tag(value)
                            }
                        }
                    }
                }
                if HealthExport.isAvailable {
                    Section(L10n.t("Apple Salut", "Apple Salud", "Apple Health")) {
                        Toggle(
                            L10n.t("Desar a Apple Salut", "Guardar en Apple Salud", "Save to Apple Health"),
                            isOn: Binding(
                                get: { model.health.isEnabled },
                                set: { enabled in
                                    Task {
                                        await model.health.setEnabled(enabled)
                                        if enabled {
                                            await model.health.sync(interventions: model.activityLog.interventions)
                                            await model.refreshFromCareLink()
                                        }
                                    }
                                }
                            )
                        )
                        if let error = model.health.lastError {
                            Text(error).font(.plex(.footnote)).foregroundStyle(.orange)
                        } else if let exportedAt = model.health.lastExportAt {
                            LabeledContent(
                                L10n.t("Darrera glucosa desada", "Última glucosa guardada", "Last glucose saved"),
                                value: exportedAt.formatted(.app(date: .omitted, time: .shortened))
                            )
                        }
                        Text(L10n.t(
                            "Només escriu: glucosa de CareLink (mai dades fictícies), i el CH i la insulina que anotes a les sessions. No en llegeix res. Si esborres una anotació, també s’esborra de Salut.",
                            "Solo escribe: glucosa de CareLink (nunca datos ficticios), y los CH y la insulina que anotas en las sesiones. No lee nada. Si borras una anotación, también se borra de Salud.",
                            "Write only: CareLink glucose (never sample data), and the carbohydrates and insulin you log in sessions. It reads nothing. Deleting an entry also removes it from Health."
                        ))
                        .font(.plex(.footnote))
                        .foregroundStyle(.secondary)
                    }
                }
                Section(L10n.t("Glucosa", "Glucosa", "Glucose")) {
                    Picker(L10n.t("Unitats", "Unidades", "Units"), selection: $displayUnit) {
                        Text(L10n.t("Com a CareLink", "Como en CareLink", "As in CareLink")).tag("auto")
                        Text("mg/dL").tag("mgdl")
                        Text("mmol/L").tag("mmol")
                    }
                    Stepper(value: $targetLow, in: 54...100, step: 1) {
                        LabeledContent(L10n.t("Franja: mínim", "Franja: mínimo", "Range: low"), value: "\(targetLow) mg/dL")
                    }
                    Stepper(value: $targetHigh, in: 120...250, step: 5) {
                        LabeledContent(L10n.t("Franja: màxim", "Franja: máximo", "Range: high"), value: "\(targetHigh) mg/dL")
                    }
                    LabeledContent(
                        L10n.t("Frescor", "Frescura", "Freshness"),
                        value: L10n.t("recent ≤ 10 min · obsoleta > 15 min", "reciente ≤ 10 min · antigua > 15 min", "recent ≤ 10 min · stale > 15 min")
                    )
                    Text(L10n.t(
                        "La franja es dibuixa a les gràfiques i dona color a la lectura, al telèfon i al Garmin: blanc dins la franja, taronja per sobre fins a 250 mg/dL, vermell per sota o per sobre de 250. No és una recomanació. La frescor és fixa per seguretat i és la mateixa a l’iPhone i al Garmin.",
                        "La franja se dibuja en las gráficas y da color a la lectura, en el teléfono y en el Garmin: blanco dentro de la franja, naranja por encima hasta 250 mg/dL, rojo por debajo o por encima de 250. No es una recomendación. La frescura es fija por seguridad y es la misma en el iPhone y el Garmin.",
                        "The range is drawn on the charts and colours the reading on the phone and the Garmin: white in range, orange above it up to 250 mg/dL, red below it or above 250. It is not a recommendation. Freshness is fixed for safety and is the same on the iPhone and the Garmin."
                    ))
                    .font(.plex(.footnote)).foregroundStyle(.secondary)
                }
                Section(L10n.t("Sincronització", "Sincronización", "Sync")) {
                    NavigationLink {
                        SyncLogView(log: model.syncLog)
                    } label: {
                        LabeledContent(
                            L10n.t("Registre", "Registro", "Log"),
                            value: "\(model.syncLog.events.count)"
                        )
                    }
                    Text(L10n.t(
                        "Amb l’app oberta, Glycosport llegeix CareLink just després de cada pujada de MiniMed Mobile (cada 5 min). En segon pla, iOS decideix quan la deixa funcionar; el registre mostra què passa realment.",
                        "Con la app abierta, Glycosport lee CareLink justo después de cada subida de MiniMed Mobile (cada 5 min). En segundo plano, iOS decide cuándo la deja funcionar; el registro muestra qué ocurre realmente.",
                        "While open, Glycosport reads CareLink right after each MiniMed Mobile upload (every 5 min). In the background, iOS decides when it may run; the log shows what actually happens."
                    ))
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)
                }
                Section(L10n.t("Perfil", "Perfil", "Profile")) {
                    TextField(L10n.t("Nom o àlies", "Nombre o alias", "Name or alias"), text: $profileAlias)
                    Text(L10n.t("L’àlies només es desa en aquest iPhone.", "El alias solo se guarda en este iPhone.", "The alias is stored only on this iPhone."))
                        .font(.plex(.footnote)).foregroundStyle(.secondary)
                }
                Section(L10n.t("Idioma", "Idioma", "Language")) {
                    Picker(L10n.t("Idioma de l’aplicació", "Idioma de la aplicación", "App language"), selection: $language) {
                        Text("Sistema").tag("system")
                        Text("Català").tag("ca")
                        Text("Español").tag("es")
                        Text("English").tag("en")
                    }
                }
                Section(L10n.t("Dades i exportació", "Datos y exportación", "Data and export")) {
                    LabeledContent(L10n.t("Sessions guardades", "Sesiones guardadas", "Saved sessions"), value: "\(model.activityLog.summaries.count)")
                    exportButton
                    Button(L10n.t("Importar sessions (JSON)", "Importar sesiones (JSON)", "Import sessions (JSON)")) { importsSessions = true }
                    Text(L10n.t("Els fitxers poden contenir glucosa i localització. Comparteix-los només amb persones de confiança.", "Los archivos pueden contener glucosa y ubicación. Compártelos solo con personas de confianza.", "Files may contain glucose and location. Share them only with trusted people."))
                        .font(.plex(.footnote)).foregroundStyle(.secondary)
                }
                Section(L10n.t("Sobre Glycosport", "Acerca de Glycosport", "About Glycosport")) {
                    LabeledContent(L10n.t("Versió", "Versión", "Version"), value: Self.version)
                    LabeledContent(L10n.t("Tipografia", "Tipografía", "Typeface"), value: "IBM Plex · SIL OFL 1.1")
                    Text(L10n.t("Glycosport és informatiu i només de lectura: no controla la bomba, no calcula dosis i no substitueix les alarmes oficials.", "Glycosport es informativo y solo de lectura: no controla la bomba, no calcula dosis y no sustituye las alarmas oficiales.", "Glycosport is informational and read only: it does not control the pump, calculate doses or replace official alarms."))
                        .font(.plex(.footnote)).foregroundStyle(.secondary)
                }
            }
            .glycosportScreen()
            .navigationTitle(L10n.t("Ajustos", "Ajustes", "Settings"))
            .sheet(item: $exportedFile) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]).ignoresSafeArea() }
            .onChange(of: displayUnit) { _, _ in model.applyDisplayUnit() }
            .sheet(isPresented: $showsCareLinkLogin) { CareLinkLoginView(session: model.careLinkSession) }
            .sheet(isPresented: $showsCareLinkConnectLogin) { CareLinkConnectLoginView(session: model.careLinkSession) }
            .sheet(isPresented: $showsCareLinkCredentials) {
                CareLinkCredentialsView(session: model.careLinkSession)
            }
            .confirmationDialog(
                L10n.t(
                    "Eliminar les dades d’identificació?",
                    "¿Eliminar los datos de identificación?",
                    "Delete sign-in details?"
                ),
                isPresented: $showsDeleteCareLinkConfirmation,
                titleVisibility: .visible
            ) {
                Button(
                    L10n.t("Eliminar de l’iPhone", "Eliminar del iPhone", "Delete from iPhone"),
                    role: .destructive
                ) {
                    model.careLinkSession.deleteSavedLogin()
                }
                Button(L10n.t("Cancel·lar", "Cancelar", "Cancel"), role: .cancel) {}
            } message: {
                Text(L10n.t(
                    "S’eliminaran de manera irreversible l’usuari i la contrasenya desats a Glycosport. No s’eliminarà ni es modificarà el compte de CareLink.",
                    "Se eliminarán de forma irreversible el usuario y la contraseña guardados en Glycosport. No se eliminará ni modificará la cuenta de CareLink.",
                    "The username and password saved in Glycosport will be permanently deleted. Your CareLink account will not be deleted or changed."
                ))
            }
            .fileImporter(isPresented: $importsSessions, allowedContentTypes: [.json]) { result in
                if case let .success(url) = result { model.importSessions(from: url) }
            }
        }
    }
}


private struct SwipeToDeleteControl: View {
    let onDeleteRequested: () -> Void
    @State private var offset: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let knobSize: CGFloat = 38
            let maximum = max(0, geometry.size.width - knobSize - 4)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.red.opacity(0.12))
                Text(L10n.t(
                    "Llisca per eliminar les dades",
                    "Desliza para eliminar los datos",
                    "Slide to delete details"
                ))
                .font(.plex(.footnote, .medium))
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity)
                Circle()
                    .fill(.red)
                    .frame(width: knobSize, height: knobSize)
                    .overlay(Image(systemName: "trash.fill").foregroundStyle(.white))
                    .offset(x: min(maximum, max(0, offset)))
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { value in
                                offset = min(maximum, max(0, value.translation.width))
                            }
                            .onEnded { _ in
                                if maximum > 0, offset >= maximum * 0.78 {
                                    onDeleteRequested()
                                }
                                withAnimation(.snappy) { offset = 0 }
                            }
                    )
            }
        }
        .frame(height: 42)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t(
            "Eliminar dades d’identificació",
            "Eliminar datos de identificación",
            "Delete sign-in details"
        ))
        .accessibilityHint(L10n.t(
            "Llisca cap a la dreta; després es demanarà confirmació.",
            "Desliza hacia la derecha; después se pedirá confirmación.",
            "Slide right; confirmation will be requested afterwards."
        ))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onDeleteRequested() }
    }
}

private struct SavedLoginIndicator: View {
    let isSaved: Bool

    var body: some View {
        HStack(spacing: 7) {
            Text(isSaved
                ? L10n.t("Desades", "Guardados", "Saved")
                : L10n.t("No desades", "No guardados", "Not saved"))
                .font(.plex(.subheadline))
                .foregroundStyle(.secondary)
            ZStack(alignment: isSaved ? .trailing : .leading) {
                Capsule()
                    .fill(isSaved ? Color.green : Color.gray.opacity(0.45))
                    .frame(width: 34, height: 20)
                Circle()
                    .fill(.white)
                    .frame(width: 16, height: 16)
                    .padding(2)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.t("Dades d’identificació", "Datos de identificación", "Sign-in details"))
        .accessibilityValue(isSaved
            ? L10n.t("Desades", "Guardados", "Saved")
            : L10n.t("No desades", "No guardados", "Not saved"))
    }
}

private struct CareLinkCredentialsView: View {
    @ObservedObject var session: CareLinkSession
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var password = ""
    @State private var showsPassword = false
    @State private var confirmsStorage = false
    @State private var errorMessage: String?
    @State private var showsVerification = false
    @State private var validationSucceeded = false

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.t("Dades de CareLink", "Datos de CareLink", "CareLink details")) {
                    TextField(L10n.t("Usuari o correu", "Usuario o correo", "Username or email"), text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        Group {
                            if showsPassword {
                                TextField(L10n.t("Contrasenya", "Contraseña", "Password"), text: $password)
                            } else {
                                SecureField(L10n.t("Contrasenya", "Contraseña", "Password"), text: $password)
                            }
                        }
                        .textContentType(.password)
                        Button {
                            showsPassword.toggle()
                        } label: {
                            Image(systemName: showsPassword ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showsPassword
                            ? L10n.t("Ocultar contrasenya", "Ocultar contraseña", "Hide password")
                            : L10n.t("Mostrar contrasenya", "Mostrar contraseña", "Show password"))
                    }
                    if session.hasSavedLogin {
                        Button {
                            do {
                                let login = try session.savedLoginForUse()
                                username = login.username
                                password = login.password
                                errorMessage = nil
                            } catch {
                                errorMessage = L10n.t(
                                    "No s’han pogut carregar les dades desades.",
                                    "No se han podido cargar los datos guardados.",
                                    "The saved details could not be loaded."
                                )
                            }
                        } label: {
                            Label(
                                L10n.t("Carregar dades desades", "Cargar datos guardados", "Load saved details"),
                                systemImage: "faceid"
                            )
                        }
                    }
                }
                Section {
                    Toggle(isOn: $confirmsStorage) {
                        Text(L10n.t(
                            "Autoritzo Glycosport a desar aquestes dades en aquest iPhone",
                            "Autorizo a Glycosport a guardar estos datos en este iPhone",
                            "I authorize Glycosport to save these details on this iPhone"
                        ))
                    }
                    Text(L10n.t(
                        "Primer comprovarem les dades al web oficial de CareLink. Només si són correctes es desaran; no s’inclouen als diagnòstics ni a les exportacions i no migren a un altre dispositiu.",
                        "Primero comprobaremos los datos en la web oficial de CareLink. Solo si son correctos se guardarán; no se incluyen en diagnósticos ni exportaciones y no migran a otro dispositivo.",
                        "We will first verify the details on the official CareLink website. They are saved only if correct; they are never included in diagnostics or exports and do not migrate to another device."
                    ))
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
                if validationSucceeded {
                    Section {
                        Label(
                            L10n.t(
                                "Dades correctes i desades de manera segura.",
                                "Datos correctos y guardados de forma segura.",
                                "The details are correct and have been saved securely."
                            ),
                            systemImage: "checkmark.circle.fill"
                        )
                        .foregroundStyle(.green)
                    }
                }
            }
            .glycosportScreen()
            .navigationTitle(session.hasSavedLogin
                ? L10n.t("Canviar identificació", "Cambiar identificación", "Change sign-in")
                : L10n.t("Desar identificació", "Guardar identificación", "Save sign-in"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("Cancel·lar", "Cancelar", "Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if validationSucceeded {
                        Button(L10n.t("Fet", "Hecho", "Done")) { dismiss() }
                    } else {
                        Button(L10n.t("Comprovar i desar", "Comprobar y guardar", "Verify and save")) {
                            errorMessage = nil
                            validationSucceeded = false
                            showsVerification = true
                        }
                        .disabled(username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty || !confirmsStorage)
                    }
                }
            }
            .sheet(isPresented: $showsVerification) {
                CareLinkLoginView(
                    session: session,
                    pendingLogin: CareLinkSavedLogin(
                        username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                        password: password
                    ),
                    onValidated: { validationSucceeded = true }
                )
            }
        }
    }
}

enum SessionExportFormat { case csv, json }

struct ExportedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Writes the session export to a temporary file. Building the rows needs the
/// log (main actor); encoding and writing run off the main thread.
@MainActor
func writeSessionExport(_ format: SessionExportFormat, from log: ActivityLog) async throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("glycosport-sessions.\(format == .json ? "json" : "csv")")
    switch format {
    case .json:
        let snapshot = log.exportSnapshot()
        try await Task.detached { try ActivityLog.encode(snapshot).write(to: url, options: .atomic) }.value
    case .csv:
        let text = log.csv()
        try await Task.detached { try Data(text.utf8).write(to: url, options: .atomic) }.value
    }
    return url
}

private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension ReadingFreshness {
    var label: String {
        switch self {
        case .recent: L10n.t("Actual", "Actual", "Current")
        case .delayed: L10n.t("Retardada", "Retrasada", "Delayed")
        case .stale: L10n.t("Dada antiga", "Dato antiguo", "Old reading")
        case .invalid: L10n.t("Hora no vàlida", "Hora no válida", "Invalid time")
        }
    }
}

extension GlucoseReading.Trend {
    var symbol: String {
        switch self {
        case .doubleUp: "↑↑"
        case .up: "↑"
        case .upRight: "↗"
        case .flat: "→"
        case .downRight: "↘"
        case .down: "↓"
        case .doubleDown: "↓↓"
        case .unknown: "?"
        }
    }
}

private struct SyncLogView: View {
    @ObservedObject var log: SyncLog

    var body: some View {
        let summary = log.summary
        List {
            Section(L10n.t("Resum", "Resumen", "Summary")) {
                LabeledContent(L10n.t("Intents", "Intentos", "Attempts"), value: "\(summary.total)")
                LabeledContent(
                    L10n.t("En segon pla", "En segundo plano", "In background"),
                    value: "\(summary.backgroundSucceeded) / \(summary.background)"
                )
                LabeledContent(
                    L10n.t("Antiguitat mitjana en rebre-la", "Antigüedad mediana al recibirla", "Median age when received"),
                    value: summary.medianReadingAgeSeconds.map { "\($0 / 60) min" } ?? "—"
                )
                LabeledContent(
                    L10n.t("Interval més llarg sense dades", "Intervalo más largo sin datos", "Longest gap without data"),
                    value: summary.longestGapSeconds.map { "\($0 / 60) min" } ?? "—"
                )
            }
            Section(L10n.t("Darrers intents", "Últimos intentos", "Latest attempts")) {
                ForEach(log.events.suffix(100).reversed()) { event in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(event.date.formatted(.app(date: .abbreviated, time: .standard)))
                            Spacer()
                            Text(event.outcome.label)
                                .foregroundStyle(event.outcome.isSuccess ? Color.primary : Color.orange)
                        }
                        .font(.plex(.subheadline))
                        Text([
                            event.trigger.label,
                            event.inBackground ? L10n.t("segon pla", "segundo plano", "background") : nil,
                            event.readingAgeSeconds.map { L10n.t("lectura de fa", "lectura de hace", "reading") + " \($0 / 60) min" },
                            event.latencyMilliseconds.map { "\($0) ms" },
                            event.sentToGarmin ? "Garmin" : nil
                        ].compactMap { $0 }.joined(separator: " · "))
                        .font(.plex(.caption))
                        .foregroundStyle(.secondary)
                        if let detail = event.detail {
                            Text(detail)
                                .font(.plexMono(.caption2))
                                .foregroundStyle(event.outcome.isSuccess ? Theme.tertiaryText : Theme.warning)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            Section {
                Text(L10n.t(
                    "Només conté hores, antiguitats, latències i el motiu dels errors (pas, adreça i codi HTTP); cap valor de glucosa, token ni identificador.",
                    "Solo contiene horas, antigüedades, latencias y el motivo de los errores (paso, dirección y código HTTP); ningún valor de glucosa, token ni identificador.",
                    "Contains only times, ages, latencies and error reasons (step, address and HTTP code); no glucose values, tokens or identifiers."
                ))
                .font(.plex(.footnote))
                .foregroundStyle(.secondary)
                Button(L10n.t("Esborrar registre", "Borrar registro", "Clear log"), role: .destructive) { log.clear() }
            }
        }
        .glycosportScreen()
        .navigationTitle(L10n.t("Sincronització", "Sincronización", "Sync"))
        .toolbar {
            ShareLink(item: log.csv, preview: SharePreview("glycosport-sync.csv"))
        }
    }
}

private extension SyncOutcome {
    var isSuccess: Bool { self == .newReading || self == .unchanged || self == .note }

    var label: String {
        switch self {
        case .newReading: L10n.t("Lectura nova", "Lectura nueva", "New reading")
        case .unchanged: L10n.t("Sense canvis", "Sin cambios", "No change")
        case .offline: L10n.t("Sense connexió", "Sin conexión", "Offline")
        case .authenticationRequired: L10n.t("Cal iniciar sessió", "Hay que iniciar sesión", "Sign-in needed")
        case .failed: L10n.t("Error", "Error", "Error")
        case .skipped: L10n.t("Omès", "Omitido", "Skipped")
        case .note: L10n.t("Nota", "Nota", "Note")
        }
    }
}

/// Fork and knife for carbohydrates, syringe for insulin, on a small disc so
/// it stays readable over the chart lines.
private struct InterventionBadge: View {
    let kind: SessionIntervention.Kind

    var body: some View {
        let color = kind == .carbohydrates ? SessionChartPalette.carbohydrates : SessionChartPalette.insulin
        Image(systemName: kind == .carbohydrates ? "fork.knife" : "syringe")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 22, height: 22)
            .background(Theme.card, in: Circle())
            .overlay(Circle().stroke(color, lineWidth: 1.5))
    }
}

/// Top of a session, chosen by the Garmin sport: a photo for cycling,
/// swimming, walking or hiking, yoga and strength or training; otherwise drawn from
/// the session itself: relief for mountain runs, the elevation profile as
/// stacked ridges when there is altitude, heart-rate bars without it.
private struct SessionHero: View {
    enum Kind { case relief, ridges, pulse }

    let summary: ActivitySummary
    let samples: [GarminActivitySample]
    let title: String
    let subtitle: String

    static func photo(sport: Int?, subSport: Int?) -> String? {
        if subSport == 19 { return "SessionYoga" }
        if subSport == 20 || sport == 10 { return "SessionStrength" }
        switch sport {
        case 2: return "SessionCycling"
        case 5: return "SessionSwimming"
        case 11, 17: return "SessionWalking"
        default: return nil
        }
    }

    static func kind(sport: Int?, subSport: Int?, altitudes: [Double]) -> Kind {
        if subSport == 19 || subSport == 20 || sport == 10 { return .pulse }
        let climb = (altitudes.max() ?? 0) - (altitudes.min() ?? 0)
        if sport == 17 || ([1, 11].contains(sport ?? -1) && climb >= 150) { return .relief }
        return altitudes.count >= 2 ? .ridges : .pulse
    }

    var body: some View {
        let altitudes = samples.compactMap(\.altitude)
        let kind = Self.kind(sport: summary.sport, subSport: summary.subSport, altitudes: altitudes)
        ZStack(alignment: .bottomLeading) {
            Group {
                if let photo = Self.photo(sport: summary.sport, subSport: summary.subSport) {
                    Image(photo).resizable().scaledToFill()
                } else {
                    art(kind, altitudes: altitudes, heartRates: samples.compactMap(\.heartRate))
                }
            }
                .frame(maxWidth: .infinity)
                .frame(height: 190)
                .clipped()
            // Strong enough for the date and title to read over any photo.
            LinearGradient(stops: [
                .init(color: Theme.card.opacity(0), location: 0.55),
                .init(color: Theme.card.opacity(0.9), location: 0.85),
                .init(color: Theme.card, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            // Sport on the left, date on the right, on one line.
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .font(.plex(.title2, .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Text(subtitle.uppercased())
                    .font(.custom(PlexFont.condensed, size: 13, relativeTo: .caption))
                    .tracking(1.2)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func art(_ kind: Kind, altitudes: [Double], heartRates: [Int]) -> some View {
        switch kind {
        case .relief:
            Image("SessionRelief")
                .resizable()
                .scaledToFill()
                .saturation(0.85)
        case .ridges:
            Canvas { context, size in
                let points = Self.resample(altitudes, to: 60)
                guard let low = points.min(), let high = points.max() else { return }
                let span = max(high - low, 1)
                // The real profile in clay on top, softer echoes of it below.
                for layer in (0..<10).reversed() {
                    var path = Path()
                    for (index, value) in points.enumerated() {
                        let x = size.width * CGFloat(index) / CGFloat(points.count - 1)
                        let wobble = layer == 0 ? 0 : sin(Double(index) * 0.22 + Double(layer) * 0.9) * 0.05
                        let y = 24 + CGFloat(layer) * 11 + size.height * 0.4 * CGFloat(1 - (value - low) / span + wobble)
                        index == 0 ? path.move(to: CGPoint(x: x, y: y)) : path.addLine(to: CGPoint(x: x, y: y))
                    }
                    context.stroke(path, with: .color(layer == 0 ? Theme.accent : Color(red: 0.60, green: 0.49, blue: 0.35).opacity(0.5 - Double(layer) * 0.04)),
                                   style: StrokeStyle(lineWidth: layer == 0 ? 2.4 : 1, lineJoin: .round))
                }
            }
            .background(Color(red: 0.94, green: 0.92, blue: 0.89))
        case .pulse:
            Canvas { context, size in
                let values = Self.resample(heartRates.map(Double.init), to: 64)
                guard let low = values.min(), let high = values.max() else { return }
                let span = max(high - low, 1)
                let step = size.width / CGFloat(values.count)
                for (index, value) in values.enumerated() {
                    let intensity = (value - low) / span
                    let height = CGFloat(0.15 + 0.85 * intensity) * (size.height - 30)
                    let bar = CGRect(x: CGFloat(index) * step + 1, y: size.height - height, width: max(step - 2.5, 1.5), height: height)
                    context.fill(Path(roundedRect: bar, cornerRadius: 1.7), with: .color(Theme.accent.opacity(0.25 + 0.55 * intensity)))
                }
            }
            .background(Color(red: 0.95, green: 0.90, blue: 0.86))
        }
    }

    /// Evenly spaced values, so long sessions draw as fast as short ones.
    static func resample(_ values: [Double], to count: Int) -> [Double] {
        guard values.count > count else { return values }
        return (0..<count).map { values[$0 * (values.count - 1) / (count - 1)] }
    }
}
