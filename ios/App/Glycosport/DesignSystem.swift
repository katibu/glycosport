import SwiftUI

/// Glycosport design tokens, "Mapa": a warm paper ground with pine ink, like a
/// printed excursion map, an earthy clay accent (distinct from Garmin's blue),
/// green only for a step that works, and amber for anything that needs
/// attention. The live reading sits on a dark instrument panel, the same ground
/// as the watch face, so it keeps night-time contrast in bright sun.
/// Every token also has its dark value, used inside that panel.
enum Theme {
    static let background = adaptive(0xFAFAFA, dark: 0x0E1311)   // the guide's paper
    static let bar = adaptive(0xFFFFFF, dark: 0x111715)
    // Same colour as list rows, so cards and lists match.
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let border = adaptive(0xE4E1D8, dark: 0x222B27)
    static let text = adaptive(0x1C3128, dark: 0xE9ECE6)
    static let secondaryText = adaptive(0x4A5B51, dark: 0xA7AFA6)
    static let tertiaryText = adaptive(0x5F6D63, dark: 0x7E8780)   // 5.2:1 on the paper
    /// Charcoal for the logo on paper.
    static let brandInk = adaptive(0x2A2E30, dark: 0xE9ECE6)
    static let accent = adaptive(0xA9603C, dark: 0xC27A56)                  // clay, darker on paper to read as text
    static let clayRed = adaptive(0xB5502F, dark: 0xC9603F)                 // glucose marks in lists
    static let success = adaptive(0x287D44, dark: 0x62B37A)       // 5.1:1 on white, also as text
    static let broken = adaptive(0xA84A33, dark: 0xB5533C)                  // brick
    static let unknown = adaptive(0x6E675E, dark: 0x6E675E)                 // stone
    static let warning = adaptive(0x9A6412, dark: 0xE8A33D)
    static let warningGround = adaptive(0xF6E7C8, dark: 0x2A2213)
    /// Ground of the instrument panel, fixed in every appearance.
    static let instrument = Color(red: 0.055, green: 0.075, blue: 0.067)    // #0E1311

    static func adaptive(_ light: UInt32, dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let lightColor = color(light), darkColor = color(dark)
        return Color(UIColor { $0.userInterfaceStyle == .dark ? darkColor : lightColor })
    }
}

extension View {
    /// Rounded card on the paper ground.
    func glycosportCard(padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.border))
    }

    /// The live reading: a dark core in a white rim, drawn in dark appearance
    /// so system and Theme colours inside it resolve to their night values.
    func glycosportInstrument(padding: CGFloat = 20) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.instrument, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .environment(\.colorScheme, .dark)
            .padding(6)
            .background(.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .shadow(color: Color(red: 0.11, green: 0.19, blue: 0.16).opacity(0.22), radius: 18, y: 10)
    }

    /// Lists and forms on the Glycosport ground instead of system grey.
    /// Titles are inline: iOS 26 draws large titles in the system font
    /// regardless of the navigation bar appearance, inline ones use Plex.
    func glycosportScreen() -> some View {
        self
            .scrollContentBackground(.hidden)
            // Lists did not leave room for the custom tab bar: their last row ended up under it.
            .contentMargins(.bottom, 56, for: .scrollContent)
            .modifier(ReadableWidth())
            .background(Theme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// On a wide screen (an open iPhone Duo) rows keep a readable width, centred, instead of running edge to edge.
/// Narrower screens keep the list's own margins.
private struct ReadableWidth: ViewModifier {
    static let maxWidth: CGFloat = 640
    @State private var margin: CGFloat = 0

    func body(content: Content) -> some View {
        Group {
            if margin > 0 {
                content.contentMargins(.horizontal, margin, for: .scrollContent)
            } else {
                content
            }
        }
        .onGeometryChange(for: CGFloat.self) { max(0, ($0.size.width - Self.maxWidth) / 2) } action: { margin = $0 }
    }
}

/// Target band drawn on glucose charts. Display only, not a recommendation.
enum GlucoseRange {
    static let lowKey = "chart.targetLow"
    static let highKey = "chart.targetHigh"
    static let defaultLow = 70
    static let defaultHigh = 180
    /// Above this the high is shown as critical, like a low.
    static let criticalHigh = 250

    enum Level: Equatable { case inRange, high, critical }

    static func level(mgdl: Int, low: Int, high: Int) -> Level {
        if mgdl < low || mgdl > criticalHigh { return .critical }
        if mgdl > high { return .high }
        return .inRange
    }

    /// Ink in range (white on the dark panel, pine on paper), dark orange above it
    /// up to 250, raspberry below range or above 250.
    static func color(mgdl: Int, low: Int, high: Int) -> Color {
        switch level(mgdl: mgdl, low: low, high: high) {
        case .inRange: Theme.adaptive(0x1C3128, dark: 0xFFFFFF)
        case .high: Color(red: 0.878, green: 0.400, blue: 0.098)       // #E06619
        case .critical: Color(red: 0.890, green: 0.043, blue: 0.361)   // #E30B5C
        }
    }
}

enum AppTab: CaseIterable, Identifiable {
    case now, sessions, settings

    var id: Self { self }

    var title: String {
        switch self {
        case .now: L10n.t("Ara", "Ahora", "Now")
        case .sessions: L10n.t("Sessions", "Sesiones", "Sessions")
        case .settings: L10n.t("Ajustos", "Ajustes", "Settings")
        }
    }

    func icon(selected: Bool) -> String {
        switch self {
        case .now: selected ? "clock.fill" : "clock"
        case .sessions: "figure.run"
        case .settings: "slider.horizontal.3"
        }
    }
}

/// Bottom bar as a floating pill with a small margin on each side: switches instantly, no glass
/// or morphing animation, fixed icon positions and 49 pt touch targets.
struct GlycosportTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selection == tab
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon(selected: isSelected))
                            .font(.system(size: 20, weight: .medium))
                            .frame(height: 24)
                            .accessibilityHidden(true)
                        // Shrinks instead of breaking mid-word; the large content viewer shows it in full.
                        Text(tab.title)
                            .font(.plex(.caption2, .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, minHeight: 49)
                    .background(isSelected ? Theme.clayRed.opacity(0.12) : .clear, in: Capsule())
                    .contentShape(Capsule())
                    .foregroundStyle(isSelected ? Theme.clayRed : Theme.tertiaryText)   // terracotta
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
        .padding(5)
        .background(Theme.bar, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
        .frame(maxWidth: 560)   // an open iPhone Duo: three tabs, not a bar across the whole screen
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

/// IBM Plex, bundled in Fonts/ under the SIL Open Font License (Fonts/LICENSE.txt).
/// PostScript names, which IBM abbreviates (Medm, SmBld, Cond).
enum PlexFont {
    static let regular = "IBMPlexSans"
    static let medium = "IBMPlexSans-Medm"
    static let semibold = "IBMPlexSans-SmBld"
    static let condensed = "IBMPlexSansCond-SmBld"
    static let mono = "IBMPlexMono"
    static let monoMedium = "IBMPlexMono-Medm"

    static let all = [regular, medium, semibold, condensed, mono, monoMedium]

    static func name(for weight: Font.Weight) -> String {
        switch weight {
        case .regular, .light, .thin, .ultraLight: regular
        case .medium: medium
        default: semibold
        }
    }

    /// Base sizes of the system text styles, so Plex scales with Dynamic Type.
    static func size(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }
}

extension Font {
    /// IBM Plex Sans for a system text style. Headlines are semibold, as in iOS.
    static func plex(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        let resolved = weight ?? (style == .headline ? .semibold : .regular)
        return .custom(PlexFont.name(for: resolved), size: PlexFont.size(for: style), relativeTo: style)
    }

    static func plexMono(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .custom(weight == .regular ? PlexFont.mono : PlexFont.monoMedium, size: PlexFont.size(for: style), relativeTo: style)
    }

    /// Condensed figures for the large glucose value.
    static func plexCondensed(size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom(PlexFont.condensed, size: size, relativeTo: style)
    }
}
