@testable import Sonas
import Foundation
import Testing

/// Verifies the palette's WCAG 2.1 contrast claims instead of trusting code comments.
@Suite("Design system contrast")
struct DesignSystemTests {
    /// WCAG 2.1 relative luminance of an sRGB hex colour such as "#1A2B4A".
    private static func luminance(_ hex: String) -> Double {
        let digits = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(digits, radix: 16) ?? 0
        let channels = [16, 8, 0].map { shift -> Double in
            let c = Double((value >> UInt64(shift)) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    /// WCAG contrast ratio between two hex colours (always >= 1).
    static func contrast(_ a: String, _ b: String) -> Double {
        let (hi, lo) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (hi + 0.05) / (lo + 0.05)
    }

    @Test
    func `contrast helper matches known values`() {
        #expect(abs(Self.contrast("#000000", "#FFFFFF") - 21) < 0.01)
        #expect(abs(Self.contrast("#777777", "#777777") - 1) < 0.001)
    }

    @Test(arguments: [
        ("panelForeground", Palette.panelForeground),
        ("secondaryLabel", Palette.secondaryLabel),
        ("accent", Palette.accent),
        ("errorRed", Palette.errorRed),
        ("successGreen", Palette.successGreen),
        ("infoBadge", Palette.infoBadge)
    ])
    func `text colours meet AA on panel background`(name: String, hex: String) {
        let ratio = Self.contrast(hex, Palette.panelBackground)
        #expect(ratio >= 4.5, "\(name) is \(ratio):1 on panelBackground")
    }

    @Test
    func `secondary label meets AA on dashboard background`() {
        #expect(Self.contrast(Palette.secondaryLabel, Palette.dashboardBackground) >= 4.5)
    }

    @Test
    func `text on status fills meets AA`() {
        // Toast: dark text on a solid errorRed fill.
        #expect(Self.contrast(Palette.dashboardBackground, Palette.errorRed) >= 4.5)
        #expect(Self.contrast(Palette.dashboardBackground, Palette.accent) >= 4.5)
    }
}
