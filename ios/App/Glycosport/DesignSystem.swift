import SwiftUI

/// Glycosport design tokens, from the design canvas: a dark, calm ground that
/// is easy to read at night and next to the watch, one cool accent for "OK"
/// and one amber for anything that needs attention.
enum Theme {
    static let background = Color(red: 0.055, green: 0.075, blue: 0.067)   // #0E1311
    static let bar = Color(red: 0.067, green: 0.090, blue: 0.082)          // #111715
    // Same colour as list rows in dark mode, so cards and lists match.
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let border = Color(red: 0.133, green: 0.169, blue: 0.153)       // #222B27
    static let text = Color(red: 0.914, green: 0.925, blue: 0.902)         // #E9ECE6
    static let secondaryText = Color(red: 0.655, green: 0.686, blue: 0.651) // #A7AFA6
    static let tertiaryText = Color(red: 0.494, green: 0.529, blue: 0.502)  // #7E8780
    static let accent = Color(red: 0.424, green: 0.788, blue: 0.847)       // #6CC9D8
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
    func glycosportScreen() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
    }
}

enum AppTab: CaseIterable, Identifiable {
    case now, sessions, connections, settings

    var id: Self { self }

    var title: String {
        switch self {
        case .now: L10n.t("Ara", "Ahora", "Now")
        case .sessions: L10n.t("Sessions", "Sesiones", "Sessions")
        case .connections: L10n.t("Connexions", "Conexiones", "Connections")
        case .settings: L10n.t("Ajustos", "Ajustes", "Settings")
        }
    }

    func icon(selected: Bool) -> String {
        switch self {
        case .now: selected ? "clock.fill" : "clock"
        case .sessions: "figure.run"
        case .connections: "point.3.connected.trianglepath.dotted"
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
                            .font(.caption2.weight(.medium))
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
