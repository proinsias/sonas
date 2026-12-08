import SwiftUI

// MARK: - Palette (single source of truth for hex values)

/// Raw hex values for the Sonas palette.
///
/// Kept separate from `Color` so unit tests can compute WCAG contrast ratios from the
/// same values the UI renders (see `DesignSystemTests`). Change a value here and the
/// contrast tests tell you immediately whether it still passes.
enum Palette {
    /// Behind all panels.
    static let dashboardBackground = "#0D1B2A"
    /// Panel surface.
    static let panelBackground = "#1A2B4A"
    /// Primary text on panels.
    static let panelForeground = "#F0F4FF"
    /// Muted secondary text.
    static let secondaryLabel = "#8B9DBF"
    /// Interactive accent (warm amber).
    static let accent = "#FFAA2C"
    /// Error / stale indicator.
    static let errorRed = "#FF7A7A"
    /// Success / active indicator.
    static let successGreen = "#4CAF82"
    /// Informational badge.
    static let infoBadge = "#5BADFF"
    /// Hairline between header and content.
    static let divider = "#2A3B5A"
}

// MARK: - Family Palette

// Sonas is a dark-first design: panels are always deep navy, because the dashboard is
// meant to live on a wall-mounted iPad or a TV in a dim room. `preferredColorScheme(.dark)`
// is applied at each app root (see `View.sonasAppearance()`) so system chrome — sheets,
// forms, sidebars — matches the panels instead of flipping to white in light mode.
//
// Contrast ratios below are measured against `panelBackground` and are asserted by
// `DesignSystemTests`.

extension Color {
    // MARK: Semantic panel colours

    /// Panel surface — deep navy.
    static let panelBackground = Color(hex: Palette.panelBackground)

    /// Primary text on panels — near-white (12.8:1).
    static let panelForeground = Color(hex: Palette.panelForeground)

    /// Accent for interactive elements — warm amber (7.4:1).
    static let accent = Color(hex: Palette.accent)

    /// Muted secondary text — slate blue (5.2:1; passes AA for body text).
    static let secondaryLabel = Color(hex: Palette.secondaryLabel)

    // MARK: Status colours

    /// Error/stale indicator — coral (5.6:1). Lightened from #E05858, which was 3.8:1 and failed AA.
    static let errorRed = Color(hex: Palette.errorRed)

    /// Success / active indicator — leaf green (5.2:1).
    static let successGreen = Color(hex: Palette.successGreen)

    /// Informational badge — sky blue (6.0:1).
    static let infoBadge = Color(hex: Palette.infoBadge)

    // MARK: Structural

    /// Divider colour between panel header and content.
    static let divider = Color(hex: Palette.divider)

    /// Dashboard background (behind all panels).
    static let dashboardBackground = Color(hex: Palette.dashboardBackground)

    /// Text/icons placed on top of a solid `errorRed` or `accent` fill (6.9:1 on errorRed).
    static let onStatusFill = Color(hex: Palette.dashboardBackground)
}

// MARK: - Gradient helpers

extension LinearGradient {
    /// Weather panel sky gradient (clear day)
    static let skyDay = LinearGradient(
        colors: [Color(hex: "#87CEEB"), Color(hex: "#4682B4")],
        startPoint: .top,
        endPoint: .bottom,
    )

    /// Weather panel sky gradient (night)
    static let skyNight = LinearGradient(
        colors: [Color(hex: "#0D1B2A"), Color(hex: "#1A2B4A")],
        startPoint: .top,
        endPoint: .bottom,
    )
}

// MARK: - Hex initialiser (internal helper)

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let red, green, blue: Double
        switch hex.count {
        case 6:
            red = Double((int >> 16) & 0xFF) / 255
            green = Double((int >> 8) & 0xFF) / 255
            blue = Double(int & 0xFF) / 255
        default:
            red = 0; green = 0; blue = 0
        }
        self.init(red: min(1, max(0, red)), green: min(1, max(0, green)), blue: min(1, max(0, blue)))
    }
}

// MARK: - App-wide appearance

extension View {
    /// Applies the Sonas appearance to an app root: dark scheme and amber tint.
    ///
    /// Call once at each platform's root view. Without it, system chrome follows the
    /// device theme while panels stay navy, producing navy cards on white sheets in light mode.
    func sonasAppearance() -> some View {
        preferredColorScheme(.dark)
            .tint(Color.accent)
    }
}
