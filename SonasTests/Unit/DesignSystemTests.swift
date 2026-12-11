import Foundation
@testable import Sonas
import SwiftUI
import Testing
#if canImport(UIKit)
    import UIKit
#endif

/// Verifies the palette's WCAG 2.1 contrast claims in BOTH themes instead of trusting comments.
@Suite("Design system")
struct DesignSystemTests {
    /// WCAG 2.1 relative luminance of an sRGB hex colour such as "#1A2B4A".
    private static func luminance(_ hex: String) -> Double {
        let rgb = rgbComponents(fromHex: hex)
        let channels = [rgb.red, rgb.green, rgb.blue].map { channel in
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    /// WCAG contrast ratio between two hex colours (always >= 1).
    static func contrast(_ first: String, _ second: String) -> Double {
        let (hi, lo) = (max(luminance(first), luminance(second)), min(luminance(first), luminance(second)))
        return (hi + 0.05) / (lo + 0.05)
    }

    private static let schemes: [ColorScheme] = [.light, .dark]

    @Test
    func `contrast helper matches known values`() {
        #expect(abs(Self.contrast("#000000", "#FFFFFF") - 21) < 0.01)
        #expect(abs(Self.contrast("#777777", "#777777") - 1) < 0.001)
    }

    @Test(arguments: [ColorScheme.light, ColorScheme.dark])
    func `text colours meet AA on panel background`(scheme: ColorScheme) {
        let bg = Palette.panelBackground.hex(for: scheme)
        let text: [(String, ThemeHex)] = [
            ("panelForeground", Palette.panelForeground),
            ("secondaryLabel", Palette.secondaryLabel),
            ("accent", Palette.accent),
            ("errorRed", Palette.errorRed),
            ("successGreen", Palette.successGreen),
            ("infoBadge", Palette.infoBadge)
        ]
        for (name, theme) in text {
            let ratio = Self.contrast(theme.hex(for: scheme), bg)
            #expect(ratio >= 4.5, "\(name) is \(ratio):1 on panelBackground (\(scheme))")
        }
    }

    @Test(arguments: [ColorScheme.light, ColorScheme.dark])
    func `labels meet AA on dashboard background`(scheme: ColorScheme) {
        let bg = Palette.dashboardBackground.hex(for: scheme)
        #expect(Self.contrast(Palette.panelForeground.hex(for: scheme), bg) >= 4.5)
        #expect(Self.contrast(Palette.secondaryLabel.hex(for: scheme), bg) >= 4.5)
    }

    @Test(arguments: [ColorScheme.light, ColorScheme.dark])
    func `text on status fills meets AA`(scheme: ColorScheme) {
        let fg = Palette.onStatusFill.hex(for: scheme)
        #expect(Self.contrast(fg, Palette.errorRed.hex(for: scheme)) >= 4.5)
        #expect(Self.contrast(fg, Palette.accent.hex(for: scheme)) >= 4.5)
    }

    /// Section tints are identity colours for icons, but are held to the text standard (4.5:1)
    /// so they can be used for text later without another check.
    @Test(arguments: [ColorScheme.light, ColorScheme.dark])
    func `section tints meet AA on panel and dashboard backgrounds`(scheme: ColorScheme) {
        let backgrounds = [
            ("panelBackground", Palette.panelBackground.hex(for: scheme)),
            ("dashboardBackground", Palette.dashboardBackground.hex(for: scheme))
        ]
        for (name, theme) in Palette.sectionTints {
            for (bgName, bg) in backgrounds {
                let ratio = Self.contrast(theme.hex(for: scheme), bg)
                #expect(ratio >= 4.5, "\(name) is \(ratio):1 on \(bgName) (\(scheme))")
            }
        }
    }

    @Test
    func `avatar initials meet AA on every avatar fill`() {
        for fill in Palette.avatarFills {
            let ratio = Self.contrast(Palette.onAvatar, fill)
            #expect(ratio >= 4.5, "\(fill) is \(ratio):1 with white initials")
        }
    }

    @Test
    func `avatar fills are distinct`() {
        #expect(Set(Palette.avatarFills).count == Palette.avatarFills.count)
    }

    @Test
    func `section tints are distinct from each other and from status colours`() {
        let reserved = [Palette.accent, Palette.errorRed, Palette.successGreen]
        let tints = Palette.sectionTints.map(\.theme)
        #expect(Set(tints.map(\.dark)).count == tints.count)
        #expect(Set(tints.map(\.light)).count == tints.count)
        for tint in tints {
            #expect(!reserved.contains(tint))
        }
    }

    #if canImport(UIKit)
        /// The rendered dynamic UIColor must match the Palette value in each trait collection.
        @Test(arguments: [UIUserInterfaceStyle.light, UIUserInterfaceStyle.dark])
        func `dynamic colours resolve to palette values`(style: UIUserInterfaceStyle) {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let scheme: ColorScheme = style == .light ? .light : .dark
            let theme = Palette.panelBackground
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            UIColor.sonas(theme).resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            let expected = rgbComponents(fromHex: theme.hex(for: scheme))
            #expect(abs(Double(red) - expected.red) < 0.002)
            #expect(abs(Double(green) - expected.green) < 0.002)
            #expect(abs(Double(blue) - expected.blue) < 0.002)
        }
    #endif
}

@Suite("AppearanceMode")
struct AppearanceModeTests {
    private static func date(hour: Int) -> (Date, Calendar) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let day = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: hour)) ?? .now
        return (day, cal)
    }

    @Test
    func `fixed modes ignore the time`() {
        let (day, cal) = Self.date(hour: 3)
        #expect(AppearanceMode.system.colorScheme(at: day, calendar: cal) == nil)
        #expect(AppearanceMode.light.colorScheme(at: day, calendar: cal) == .light)
        #expect(AppearanceMode.dark.colorScheme(at: day, calendar: cal) == .dark)
    }

    @Test(arguments: [
        (0, ColorScheme.dark),
        (6, .dark),
        (7, .light),
        (12, .light),
        (18, .light),
        (19, .dark),
        (23, .dark)
    ])
    func `auto switches at 7am and 7pm`(hour: Int, expected: ColorScheme) {
        let (day, cal) = Self.date(hour: hour)
        #expect(AppearanceMode.auto.colorScheme(at: day, calendar: cal) == expected)
    }

    @Test
    func `raw values round trip`() {
        for mode in AppearanceMode.allCases {
            #expect(AppearanceMode(rawValue: mode.rawValue) == mode)
        }
    }

    @Test
    func `next cycles through every mode and wraps`() {
        var mode = AppearanceMode.system
        var seen: [AppearanceMode] = []
        for _ in AppearanceMode.allCases {
            seen.append(mode)
            mode = mode.next
        }
        #expect(seen == AppearanceMode.allCases)
        #expect(mode == .system)
    }
}
