import SwiftUI

// MARK: - AppearanceMode

/// User-selectable appearance. Lives in `App/` (not `Shared/`) because it reads `AppConfiguration`,
/// which the watchOS target does not include; watchOS is dark-only.
enum AppearanceMode: String, CaseIterable, Identifiable, Sendable {
    /// Follow the device (Apple TV: Settings > General > Appearance).
    case system
    case light
    case dark
    /// Light by day, dark by night.
    case auto

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        case .auto: "Auto (time of day)"
        }
    }

    /// Compact label for tight UI such as the tvOS footer chip.
    var shortTitle: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        case .auto: "Auto"
        }
    }

    /// The next mode in the cycle system -> light -> dark -> auto -> system.
    var next: AppearanceMode {
        let all = Self.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }

    /// Hour (24h clock) at which `.auto` switches to light.
    static let autoLightStartHour = 7
    /// Hour (24h clock) at which `.auto` switches to dark.
    static let autoDarkStartHour = 19

    /// True between `autoLightStartHour` (inclusive) and `autoDarkStartHour` (exclusive).
    static func isDaytime(_ date: Date, calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return (autoLightStartHour ..< autoDarkStartHour).contains(hour)
    }

    /// The scheme to force, or `nil` to follow the system.
    ///
    /// - Parameters:
    ///   - date: The moment to evaluate (only used by `.auto`).
    ///   - calendar: Calendar whose time zone defines "daytime".
    ///
    /// ```
    /// AppearanceMode.dark.colorScheme(at: .now) == .dark   // true
    /// AppearanceMode.system.colorScheme(at: .now) == nil   // true
    /// ```
    func colorScheme(at date: Date, calendar: Calendar = .current) -> ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        case .auto: Self.isDaytime(date, calendar: calendar) ? .light : .dark
        }
    }
}

// MARK: - App root modifier

/// Applies the user's `AppearanceMode` to an app root. `.auto` re-evaluates every minute.
private struct SonasAppearance: ViewModifier {
    @State private var config = AppConfiguration.shared
    @State private var now = Date.now

    func body(content: Content) -> some View {
        content
            .preferredColorScheme(config.appearanceMode.colorScheme(at: now))
            .tint(Color.accent)
            .task(id: config.appearanceMode) {
                guard config.appearanceMode == .auto else { return }
                while !Task.isCancelled {
                    now = .now
                    try? await Task.sleep(for: .seconds(60))
                }
            }
    }
}

extension View {
    /// Applies the Sonas appearance (user-selected mode + amber tint). Call once at each app root.
    func sonasAppearance() -> some View {
        modifier(SonasAppearance())
    }
}
