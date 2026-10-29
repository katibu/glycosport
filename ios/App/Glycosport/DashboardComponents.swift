import SwiftUI

// Dashboard building blocks from the Glycosport design: the current value,
// how fresh it is, and which link of the data path is failing.

enum DataPathNode: CaseIterable {
    case pump, miniMedMobile, careLink, iPhone, garmin

    var title: String { title(for: .careLink) }

    /// With a sensor-only cloud the path is sensor, its cloud, iPhone, Garmin.
    func title(for source: SourceKind) -> String {
        switch self {
        case .pump: source == .careLink ? L10n.t("Bomba", "Bomba", "Pump") : "Sensor"
        case .miniMedMobile: "MiniMed Mobile"
        case .careLink: source.title
        case .iPhone: "iPhone"
        case .garmin: "Garmin"
        }
    }

    static func path(for source: SourceKind) -> [DataPathNode] {
        source == .careLink ? allCases : allCases.filter { $0 != .miniMedMobile }
    }
}

enum DataPathState: Equatable { case ok, warning, broken, unknown }

struct DataPathStatus: Equatable {
    let states: [DataPathNode: DataPathState]
    /// Explanation of the first failing link, if any.
    let message: String?
    var source: SourceKind = .careLink

    static func evaluate(
        reading: GlucoseReading?,
        lastUpload: Date?,
        pumpInRange: Bool?,
        isOnline: Bool,
        careLinkStatus: ConnectionStatus,
        lastSyncFailed: Bool,
        garminStatus: GarminBridge.Status,
        source: SourceKind = .careLink,
        now: Date
    ) -> DataPathStatus {
        #if DEBUG
        // Simulator screenshots: every link as it looks when everything works.
        if ProcessInfo.processInfo.arguments.contains("-demoConnected") {
            return DataPathStatus(states: Dictionary(uniqueKeysWithValues: DataPathNode.allCases.map { ($0, .ok) }), message: nil, source: source)
        }
        #endif
        let policy = FreshnessPolicy.standard
        var states: [DataPathNode: DataPathState] = [.iPhone: .ok]
        var message: String?

        let cloud = source.title
        if !isOnline, source != .careLink {
            states[.careLink] = .broken
            message = L10n.t("Sense connexió a Internet: \(cloud) no es pot consultar.", "Sin conexión a Internet: \(cloud) no se puede consultar.", "No Internet connection: \(cloud) cannot be reached.")
        } else if !isOnline {
            states[.careLink] = .broken
            message = L10n.t(
                "Sense connexió a Internet. Sense cobertura, MiniMed Mobile tampoc pot pujar lectures a CareLink: mira la bomba per al valor actual.",
                "Sin conexión a Internet. Sin cobertura, MiniMed Mobile tampoco puede subir lecturas a CareLink: mira la bomba para el valor actual.",
                "No Internet connection. Without coverage MiniMed Mobile cannot upload readings to CareLink either: check the pump for the current value."
            )
        } else if careLinkStatus == .disconnected || careLinkStatus == .sessionExpired {
            states[.careLink] = .broken
            message = L10n.t("Cal tornar a connectar \(cloud).", "Hay que volver a conectar \(cloud).", "\(cloud) needs to be connected again.")
        } else {
            states[.careLink] = lastSyncFailed ? .warning : .ok
            if lastSyncFailed {
                message = L10n.t(
                    "L’última consulta a \(cloud) ha fallat; es tornarà a provar sola.",
                    "La última consulta a \(cloud) ha fallado; se volverá a intentar sola.",
                    "The last \(cloud) request failed; it will retry automatically."
                )
            }
        }

        // Upstream of a sensor cloud there is only the sensor, known by the age of its reading.
        if source != .careLink {
            if states[.careLink] == .broken || reading == nil {
                states[.pump] = .unknown
            } else if let reading {
                switch policy.classify(sourceTimestamp: reading.sourceTimestamp, now: now) {
                case .recent: states[.pump] = .ok
                case .delayed: states[.pump] = .warning
                case .stale, .invalid:
                    states[.pump] = .broken
                    message = message ?? L10n.t(
                        "\(cloud) no té cap lectura nova del sensor. Comprova el sensor i l’app del sensor al telèfon.",
                        "\(cloud) no tiene ninguna lectura nueva del sensor. Comprueba el sensor y la app del sensor en el teléfono.",
                        "\(cloud) has no new sensor reading. Check the sensor and the sensor's app on the phone.")
                }
            }
        // Upstream of CareLink we only know what CareLink reports.
        } else if states[.careLink] == .broken || lastUpload == nil {
            states[.miniMedMobile] = .unknown
            states[.pump] = .unknown
        } else if let lastUpload {
            switch policy.classify(sourceTimestamp: lastUpload, now: now) {
            case .recent: states[.miniMedMobile] = .ok
            case .delayed: states[.miniMedMobile] = .warning
            case .stale, .invalid: states[.miniMedMobile] = .broken
            }
            if states[.miniMedMobile] == .broken {
                states[.pump] = .unknown
                message = message ?? L10n.t(
                    "MiniMed Mobile no puja dades a CareLink des de fa \(minutes(since: lastUpload, now: now)) min. Comprova el telèfon amb MiniMed Mobile i la seva cobertura.",
                    "MiniMed Mobile no sube datos a CareLink desde hace \(minutes(since: lastUpload, now: now)) min. Comprueba el teléfono con MiniMed Mobile y su cobertura.",
                    "MiniMed Mobile has not uploaded to CareLink for \(minutes(since: lastUpload, now: now)) min. Check the phone running MiniMed Mobile and its coverage."
                )
            } else if pumpInRange == false {
                states[.pump] = .broken
                message = message ?? L10n.t(
                    "La bomba no està a l’abast de MiniMed Mobile.",
                    "La bomba no está al alcance de MiniMed Mobile.",
                    "The pump is out of MiniMed Mobile's range."
                )
            } else if let reading,
                      policy.classify(sourceTimestamp: reading.sourceTimestamp, now: now) != .recent {
                // Uploads arrive but carry no new sensor glucose.
                states[.pump] = .warning
                message = message ?? L10n.t(
                    "CareLink rep dades de la bomba, però no hi ha glucosa nova del sensor.",
                    "CareLink recibe datos de la bomba, pero no hay glucosa nueva del sensor.",
                    "CareLink receives pump data, but there is no new sensor glucose."
                )
            } else {
                states[.pump] = reading == nil ? .unknown : .ok
            }
        }

        switch garminStatus {
        case .notSelected: states[.garmin] = .unknown
        case .disconnected:
            states[.garmin] = .broken
            message = message ?? L10n.t("El Garmin no està connectat.", "El Garmin no está conectado.", "The Garmin is not connected.")
        case .connecting: states[.garmin] = .warning
        case .ready, .sending, .queued, .sent: states[.garmin] = .ok
        }
        return DataPathStatus(states: states, message: message, source: source)
    }

    private static func minutes(since date: Date, now: Date) -> Int {
        max(0, Int(now.timeIntervalSince(date) / 60))
    }
}

struct GlucoseHeroCard: View {
    let reading: GlucoseReading
    let now: Date
    @AppStorage(GlucoseRange.lowKey) private var targetLow = GlucoseRange.defaultLow
    @AppStorage(GlucoseRange.highKey) private var targetHigh = GlucoseRange.defaultHigh

    var body: some View {
        let freshness = FreshnessPolicy.standard.classify(sourceTimestamp: reading.sourceTimestamp, now: now)
        let isCurrent = freshness == .recent || freshness == .delayed
        let ageMinutes = max(0, Int(now.timeIntervalSince(reading.sourceTimestamp) / 60))
        let valueColor = isCurrent ? GlucoseRange.color(mgdl: reading.glucose, low: targetLow, high: targetHigh) : Color.secondary
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(isCurrent
                     ? L10n.t("Glucosa del sensor", "Glucosa del sensor", "Sensor glucose")
                     : L10n.t("Última lectura coneguda", "Última lectura conocida", "Last known reading"))
                    .font(.plex(.subheadline))
                    .foregroundStyle(.secondary)
                Spacer()
                FreshnessBadge(freshness: freshness)
            }
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(reading.displayValue)
                    .font(.plexCondensed(size: 96))
                    .monospacedDigit()
                    // At the largest text sizes the value shrinks rather than wrapping ("11" / "2").
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    // An old value stays visible for context but is crossed out.
                    .strikethrough(!isCurrent, color: .secondary)
                    .foregroundStyle(valueColor)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isCurrent ? reading.trend.symbol : "—")
                        .font(.plex(.largeTitle, .semibold))
                        .foregroundStyle(valueColor)
                    Text(reading.unitLabel)
                        .font(.plex(.subheadline))
                        .foregroundStyle(.secondary)
                }
            }
            (Text(L10n.t("Fa ", "Hace ", "")) + Text(readingAge(minutes: ageMinutes)).bold()
                + Text(L10n.t("", "", " ago"))
                + Text(" · " + L10n.t("mesurada a les ", "medida a las ", "measured at ")
                       + reading.sourceTimestamp.formatted(.app(date: .omitted, time: .shortened)))
                    .foregroundStyle(.secondary))
                .font(.plex(.subheadline))
                .foregroundStyle(freshness == .recent ? Color.primary : Theme.warning)
            FreshnessBar(ageSeconds: now.timeIntervalSince(reading.sourceTimestamp))
        }
        .padding(.vertical, 6)
        // One sentence for VoiceOver instead of the glyphs ("↘", "—") and fragments.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(isCurrent: isCurrent, freshness: freshness, ageMinutes: ageMinutes))
    }

    private func accessibilityText(isCurrent: Bool, freshness: ReadingFreshness, ageMinutes: Int) -> String {
        let value = "\(reading.displayValue) \(reading.unitLabel)"
        let age = L10n.t("fa ", "hace ", "") + readingAge(minutes: ageMinutes) + L10n.t("", "", " ago")
        guard isCurrent else {
            return L10n.t("Lectura antiga", "Lectura antigua", "Old reading") + ": \(value), \(age)."
        }
        let range = switch GlucoseRange.level(mgdl: reading.glucose, low: targetLow, high: targetHigh) {
        case .inRange: L10n.t("dins la franja", "dentro de la franja", "in range")
        case .high: L10n.t("per sobre de la franja", "por encima de la franja", "above range")
        case .critical: reading.glucose < targetLow
            ? L10n.t("crític: per sota de la franja", "crítico: por debajo de la franja", "critical: below range")
            : L10n.t("crític: per sobre de \(GlucoseRange.criticalHigh) mg/dL", "crítico: por encima de \(GlucoseRange.criticalHigh) mg/dL", "critical: above \(GlucoseRange.criticalHigh) mg/dL")
        }
        return L10n.t("Glucosa del sensor", "Glucosa del sensor", "Sensor glucose")
            + ": \(value), \(range), \(reading.trend.spokenLabel). \(freshness.label), \(age)."
    }
}

private struct FreshnessBadge: View {
    let freshness: ReadingFreshness

    var body: some View {
        let isRecent = freshness == .recent
        Label(freshness.label, systemImage: isRecent ? "circle.fill" : "exclamationmark.triangle.fill")
            .labelStyle(.titleAndIcon)
            .font(.plex(.caption, .semibold))
            .foregroundStyle(isRecent ? Theme.accent : Theme.warning)
            .imageScale(.small)
    }
}

/// Three zones from the shared policy: recent, delayed, stale.
private struct FreshnessBar: View {
    let ageSeconds: TimeInterval

    var body: some View {
        let policy = FreshnessPolicy.standard
        let zone = ageSeconds <= policy.recentThrough ? 0 : (ageSeconds <= policy.delayedThrough ? 1 : 2)
        VStack(spacing: 4) {
            GeometryReader { geometry in
                let recentWidth = geometry.size.width * 0.5
                let delayedWidth = geometry.size.width * 0.25
                HStack(spacing: 3) {
                    Capsule().fill(zone == 0 ? Theme.accent : Color.secondary.opacity(0.25))
                        .frame(width: recentWidth)
                    Capsule().fill(zone == 1 ? Theme.warning : Color.secondary.opacity(0.25))
                        .frame(width: delayedWidth)
                    Capsule().fill(zone == 2 ? Theme.warning : Color.secondary.opacity(0.25))
                }
            }
            .frame(height: 6)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Text("0")
                    Text("\(Int(policy.recentThrough / 60)) min").offset(x: geometry.size.width * 0.5 - 12)
                    Text("\(Int(policy.delayedThrough / 60)) min").offset(x: geometry.size.width * 0.75 - 6)
                }
            }
            .frame(height: 12)
            .font(.plex(.caption2).monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }
}

/// CareLink answers, but MiniMed Mobile has stopped uploading pump data:
/// the connection of Glycosport is fine and must not be reset.
struct UploadGapNotice: View {
    let lastUpload: Date

    var body: some View {
        let time = lastUpload.formatted(.app(date: .omitted, time: .shortened))
        Label {
            Text(L10n.t(
                "CareLink està connectat, però MiniMed Mobile no hi puja dades des de les \(time). Comprova MiniMed Mobile i la bomba; no cal tornar a connectar Glycosport.",
                "CareLink está conectado, pero MiniMed Mobile no sube datos desde las \(time). Comprueba MiniMed Mobile y la bomba; no hace falta volver a conectar Glycosport.",
                "CareLink is connected, but MiniMed Mobile has not uploaded since \(time). Check MiniMed Mobile and the pump; Glycosport does not need to be reconnected."
            ))
            .font(.plex(.footnote))
        } icon: {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
        }
        .foregroundStyle(Theme.warning)
    }
}

struct OfflineBanner: View {
    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("Sense connexió a Internet", "Sin conexión a Internet", "No Internet connection"))
                    .font(.plex(.subheadline, .semibold))
                Text(L10n.t(
                    "Es mostra l’última lectura coneguda. Es reprendrà sola quan torni la cobertura.",
                    "Se muestra la última lectura conocida. Se reanudará sola cuando vuelva la cobertura.",
                    "Showing the last known reading. It resumes by itself when coverage returns."
                ))
                .font(.plex(.footnote))
            }
        } icon: {
            Image(systemName: "wifi.slash")
        }
        .foregroundStyle(Theme.warning)
    }
}

struct DataPathView: View {
    let status: DataPathStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("Camí de la dada", "Camino del dato", "Data path"))
                .font(.plex(.subheadline))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 0) {
                ForEach(DataPathNode.path(for: status.source), id: \.self) { node in
                    let state = status.states[node] ?? .unknown
                    VStack(spacing: 6) {
                        DataPathIcon(state: state)
                        Text(node.title(for: status.source))
                            .font(.plex(.caption2))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(state == .unknown ? Color.secondary : Color.primary)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(node.title(for: status.source)): \(state.accessibilityLabel)")
                }
            }
            if let message = status.message {
                Text(message)
                    .font(.plex(.footnote))
                    .foregroundStyle(Theme.warning)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct DataPathIcon: View {
    let state: DataPathState

    var body: some View {
        switch state {
        case .ok:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.success)
        case .warning:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.warning)
        case .broken:
            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.broken)
        case .unknown:
            Image(systemName: "circle.dashed").foregroundStyle(Theme.unknown)
        }
    }
}

private extension DataPathState {
    var accessibilityLabel: String {
        switch self {
        case .ok: L10n.t("correcte", "correcto", "working")
        case .warning: L10n.t("amb retard", "con retraso", "delayed")
        case .broken: L10n.t("interromput", "interrumpido", "interrupted")
        case .unknown: L10n.t("desconegut", "desconocido", "unknown")
        }
    }
}

/// "6 min", "5 h", "14 dies": an old reading after days off (a sensor change, a trip) stays readable.
fileprivate func readingAge(minutes: Int) -> String {
    if minutes < 120 { return "\(minutes) min" }
    if minutes < 48 * 60 { return "\(minutes / 60) h" }
    return "\(minutes / (24 * 60)) " + L10n.t("dies", "días", "days")
}
