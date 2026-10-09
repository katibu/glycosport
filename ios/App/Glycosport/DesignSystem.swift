import SwiftUI

/// Glycosport design tokens, from the design canvas: a dark, calm ground that
/// is easy to read at night and next to the watch, an earthy clay accent
/// (distinct from Garmin's blue), green only for a step that works, and amber
/// for anything that needs attention. Charts keep their own palette.
enum Theme {
    static let background = Color(red: 0.055, green: 0.075, blue: 0.067)   // #0E1311
    static let bar = Color(red: 0.067, green: 0.090, blue: 0.082)          // #111715
    // Same colour as list rows in dark mode, so cards and lists match.
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let border = Color(red: 0.133, green: 0.169, blue: 0.153)       // #222B27
    static let text = Color(red: 0.914, green: 0.925, blue: 0.902)         // #E9ECE6
    static let secondaryText = Color(red: 0.655, green: 0.686, blue: 0.651) // #A7AFA6
    static let tertiaryText = Color(red: 0.494, green: 0.529, blue: 0.502)  // #7E8780
    static let accent = Color(red: 0.761, green: 0.478, blue: 0.337)       // #C27A56 clay
    static let clayRed = Color(red: 0.788, green: 0.376, blue: 0.247)     // #C9603F glucose marks in lists
    static let success = Color(red: 0.384, green: 0.702, blue: 0.478)      // #62B37A
    static let broken = Color(red: 0.710, green: 0.325, blue: 0.235)       // #B5533C brick
    static let unknown = Color(red: 0.431, green: 0.404, blue: 0.369)      // #6E675E stone
    static let warning = Color(red: 0.910, green: 0.639, blue: 0.239)      // #E8A33D
    static let warningGround = Color(red: 0.165, green: 0.133, blue: 0.075) // #2A2213
}

extension View {
    /// Rounded card on the dark ground.
    func glycosportCard(padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.border))
    }

    /// Lists and forms on the Glycosport ground instead of system black.
    /// Titles are inline: iOS 26 draws large titles in the system font
    /// regardless of the navigation bar appearance, inline ones use Plex.
    func glycosportScreen() -> some View {
        self
            .scrollContentBackground(.hidden)
            // Lists did not leave room for the custom tab bar: their last row ended up under it.
            .contentMargins(.bottom, 56, for: .scrollContent)
            .background(Theme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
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

    /// White in range, dark orange above it up to 250, raspberry below range or above 250.
    static func color(mgdl: Int, low: Int, high: Int) -> Color {
        switch level(mgdl: mgdl, low: low, high: high) {
        case .inRange: .white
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

/// Opaque bottom bar: switches instantly, no glass or morphing animation,
/// fixed icon positions and 49 pt touch targets.
struct GlycosportTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selection == tab
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon(selected: isSelected))
                            .font(.system(size: 20, weight: .medium))
                            .frame(height: 24)
                        Text(tab.title)
                            .font(.plex(.caption2, .medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 49)
                    .contentShape(Rectangle())
                    .foregroundStyle(isSelected ? Theme.accent : Theme.tertiaryText)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.top, 6)
        .background(Theme.bar.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Theme.border.frame(height: 1) }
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
