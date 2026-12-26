import SwiftUI

// MARK: - Dynamic Type Scale Definitions

// All text styles use system font to respect user's Dynamic Type preferences.
// Custom sizes (`displayNumeral(size:)`) grow with Dynamic Type only when the caller scales them with
// `@ScaledMetric`, and nothing clamps them: a layout that must stay bounded at accessibility sizes has to
// handle that itself.

extension Font {
    // MARK: Panel titles

    // Title for panel headers (e.g., "Weather", "Tasks").
    //
    // Deliberately quiet: the data is the hero of a card, not its label (as in Apple's Weather,
    // Fitness and widget cards). tvOS text styles are already ~2x phone sizes, so a smaller style
    // keeps headers proportionate there.
    #if os(tvOS)
        static let panelTitle: Font = .title3.weight(.semibold)
    #else
        static let panelTitle: Font = .headline
    #endif

    /// Section header within a panel
    static let sectionHeader: Font = .headline

    // MARK: Data display

    /// Primary data value — large prominent display (e.g., temperature "22°").
    /// Regular (not light) weight: light weights lose legibility below ~48 pt. Use
    /// `displayNumeral(size:)` for anything larger.
    static let dataLarge: Font = .system(.largeTitle, design: .rounded)

    /// Secondary data value (e.g., humidity "68%")
    static let dataMedium: Font = .system(.title3, design: .rounded).weight(.medium)

    /// Supplementary data label (e.g., "Feels like 19°")
    static let dataSmall: Font = .system(.callout, design: .rounded)

    /// The one style for big hero numerals (clocks, hero temperatures) on every platform:
    /// light, rounded. Pair with `.monospacedDigit()` for values that tick.
    ///
    /// Callers pass a size from `@ScaledMetric` where the text should grow with Dynamic Type.
    /// The ambient screensaver is the one exception: it uses `.thin` to light fewer pixels.
    ///
    /// - Parameter size: Point size; intended for 40 pt and up.
    static func displayNumeral(size: CGFloat) -> Font {
        .system(size: size, weight: .light, design: .rounded)
    }

    // MARK: Body and labels

    // NOTE: the previous `Font.body` and `Font.caption` redeclarations here simply aliased the
    // SwiftUI styles of the same name (`static let body: Font = .body`), which shadows the system
    // member and is self-referential. They are removed; `.font(.body)` / `.font(.caption)` now
    // resolve to SwiftUI directly. Use the semantic tokens below for new code.

    /// Primary row text (event titles, task names, member names).
    static let rowTitle: Font = .body

    // Secondary row text (due dates, locations, times). Never smaller than `.callout` on tvOS:
    // Apple's guidance for 10-foot UI is ~29 pt minimum for anything meant to be read.
    #if os(tvOS)
        static let rowDetail: Font = .callout
    #else
        static let rowDetail: Font = .caption
    #endif

    // Fine print — timestamps, "Last updated" badges.
    #if os(tvOS)
        static let timestamp: Font = .footnote
    #else
        static let timestamp: Font = .caption2
    #endif

    /// Symbol above a quiet empty or info message in a tile (`TVPlaceholder`). Scales with the
    /// text style, so it needs no point-size literal.
    static let placeholderSymbol: Font = .largeTitle

    // MARK: Interactive elements

    /// Button label text
    static let buttonLabel: Font = .callout.weight(.medium)
}

// MARK: - Line spacing constants

extension CGFloat {
    /// Standard line spacing for list rows in panels
    static let rowLineSpacing: CGFloat = 4
    /// Tight line spacing for data displays
    static let dataLineSpacing: CGFloat = 2
}
