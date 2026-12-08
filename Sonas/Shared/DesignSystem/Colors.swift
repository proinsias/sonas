import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif
#if canImport(AppKit)
    import AppKit
#endif

// MARK: - Palette (single source of truth for hex values)

/// A colour with a value for each appearance.
struct ThemeHex: Equatable {
    let light: String
    let dark: String

    /// Hex for the given scheme.
    func hex(for scheme: ColorScheme) -> String {
        scheme == .light ? light : dark
    }
}

/// Raw hex values for the Sonas palette, light and dark.
///
/// Kept separate from `Color` so unit tests can compute WCAG contrast ratios from the
/// same values the UI renders (see `DesignSystemTests`). Change a value here and the
/// contrast tests tell you immediately whether it still passes in both themes.
///
/// Dark is the primary design (deep navy, for dim rooms); light is a bright-room variant
/// with white cards on a cool grey canvas and darker accents so text keeps AA contrast.
enum Palette {
    /// Behind all panels.
    static let dashboardBackground = ThemeHex(light: "#EEF2F8", dark: "#0D1B2A")
    /// Panel surface.
    static let panelBackground = ThemeHex(light: "#FFFFFF", dark: "#1A2B4A")
    /// Primary text on panels.
    static let panelForeground = ThemeHex(light: "#12213A", dark: "#F0F4FF")
    /// Muted secondary text.
    static let secondaryLabel = ThemeHex(light: "#4F5F7D", dark: "#8B9DBF")
    /// Interactive accent (amber; burnt amber in light so it stays legible on white).
    static let accent = ThemeHex(light: "#9A5200", dark: "#FFAA2C")
    /// Error / stale indicator.
    static let errorRed = ThemeHex(light: "#C42B2B", dark: "#FF7A7A")
    /// Success / active indicator.
    static let successGreen = ThemeHex(light: "#1B7A50", dark: "#4CAF82")
    /// Informational badge.
    static let infoBadge = ThemeHex(light: "#1565C0", dark: "#5BADFF")
    /// Hairline between header and content (decorative; not required to meet text contrast).
    static let divider = ThemeHex(light: "#D5DDEB", dark: "#2A3B5A")
    /// Text/icons drawn on a solid `errorRed` or `accent` fill.
    static let onStatusFill = ThemeHex(light: "#FFFFFF", dark: "#0D1B2A")
}

// MARK: - Family Palette

// Colours are dynamic: they resolve per appearance, so `preferredColorScheme` (see
// `View.sonasAppearance`) switches the whole app. watchOS has no UIKit/AppKit dynamic colours and
// is dark-only, so it uses the dark values.
//
// Contrast ratios are asserted by `DesignSystemTests` for both appearances.

extension Color {
    // MARK: Semantic panel colours

    /// Panel surface.
    static let panelBackground = Color(theme: Palette.panelBackground)

    /// Primary text on panels (dark 12.8:1, light 16.1:1).
    static let panelForeground = Color(theme: Palette.panelForeground)

    /// Accent for interactive elements (dark 7.4:1, light 5.9:1).
    static let accent = Color(theme: Palette.accent)

    /// Muted secondary text (dark 5.2:1, light 6.4:1).
    static let secondaryLabel = Color(theme: Palette.secondaryLabel)

    // MARK: Status colours

    /// Error/stale indicator (dark 5.6:1, light 5.6:1). Dark was lightened from #E05858 (3.8:1, failed AA).
    static let errorRed = Color(theme: Palette.errorRed)

    /// Success / active indicator (dark 5.2:1, light 5.3:1).
    static let successGreen = Color(theme: Palette.successGreen)

    /// Informational badge (dark 6.0:1, light 5.8:1).
    static let infoBadge = Color(theme: Palette.infoBadge)

    // MARK: Structural

    /// Divider colour between panel header and content.
    static let divider = Color(theme: Palette.divider)

    /// Dashboard background (behind all panels).
    static let dashboardBackground = Color(theme: Palette.dashboardBackground)

    /// Text/icons placed on a solid `errorRed` or `accent` fill.
    static let onStatusFill = Color(theme: Palette.onStatusFill)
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

// MARK: - Hex parsing

/// Parses "#RRGGBB" into 0...1 sRGB components. Invalid input yields black.
func rgbComponents(fromHex hex: String) -> (red: Double, green: Double, blue: Double) {
    let digits = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    var int: UInt64 = 0
    Scanner(string: digits).scanHexInt64(&int)
    guard digits.count == 6 else { return (0, 0, 0) }
    return (
        Double((int >> 16) & 0xFF) / 255,
        Double((int >> 8) & 0xFF) / 255,
        Double(int & 0xFF) / 255
    )
}

extension Color {
    /// Static sRGB colour from "#RRGGBB".
    init(hex: String) {
        let c = rgbComponents(fromHex: hex)
        self.init(red: c.red, green: c.green, blue: c.blue)
    }

    /// Colour that resolves to `theme.light` or `theme.dark` depending on the active appearance.
    init(theme: ThemeHex) {
        #if canImport(UIKit)
            self.init(uiColor: UIColor.sonas(theme))
        #elseif canImport(AppKit)
            self.init(nsColor: NSColor(name: nil) { appearance in
                let isLight = appearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua
                let c = rgbComponents(fromHex: isLight ? theme.light : theme.dark)
                return NSColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: 1)
            })
        #else
            // watchOS: dark only.
            self.init(hex: theme.dark)
        #endif
    }
}

#if canImport(UIKit)
    extension UIColor {
        /// Dynamic colour resolving per `userInterfaceStyle`; anything but `.light` gets the dark value.
        static func sonas(_ theme: ThemeHex) -> UIColor {
            UIColor { traits in
                let c = rgbComponents(fromHex: traits.userInterfaceStyle == .light ? theme.light : theme.dark)
                return UIColor(red: c.red, green: c.green, blue: c.blue, alpha: 1)
            }
        }
    }
#endif
