import Foundation

// MARK: - NotificationKind

/// The notifications the Mac app can post. Each has its own switch in Settings.
enum NotificationKind {
    case arrivals
    case events
}

// MARK: - NotificationPreferences

/// The rules for the notification switches: both are off until the user turns one on, and turning one on is
/// when the system permission is asked for. Kept apart from UserNotifications so it can be tested anywhere.
@MainActor
enum NotificationPreferences {
    nonisolated static func isEnabled(_ kind: NotificationKind, in config: AppConfiguration) -> Bool {
        switch kind {
        case .arrivals: config.notifyArrivals
        case .events: config.notifyEvents
        }
    }

    /// Turns a switch on or off and returns what it ended up as. Turning on asks `authorize` first; if the
    /// user (or an earlier decision) says no, the switch stays off, so it never claims notifications that
    /// the system will drop.
    @discardableResult
    static func set(
        _ kind: NotificationKind,
        enabled: Bool,
        in config: AppConfiguration,
        authorize: () async -> Bool
    ) async -> Bool {
        let result = enabled ? await authorize() : false
        switch kind {
        case .arrivals: config.notifyArrivals = result
        case .events: config.notifyEvents = result
        }
        return result
    }

    /// Mac users who had notifications before these switches existed keep them: if macOS permission is already
    /// granted and the user has never touched a switch, both go on. Anyone else starts with both off. Once either
    /// switch has been set, this does nothing, so it never undoes a choice.
    static func adoptExistingPermission(in config: AppConfiguration, isAuthorized: () async -> Bool) async {
        guard !config.hasChosenNotifications, await isAuthorized() else { return }
        config.notifyArrivals = true
        config.notifyEvents = true
    }
}
