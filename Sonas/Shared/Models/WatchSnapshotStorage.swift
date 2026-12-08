import Foundation

// MARK: - WatchSnapshotStorage

/// Persists the latest `WatchSnapshot` where both the watch app and its complications (a separate
/// widget extension process) can read it: an App Group `UserDefaults` suite.
///
/// Falls back to `.standard` when the group isn't available (previews, unsigned test hosts) so
/// callers never need to special-case that.
enum WatchSnapshotStorage {
    /// Must match the `com.apple.security.application-groups` entitlement on both watch targets.
    static let appGroupID = "group.com.sonas.watch"
    static let defaultsKey = "sonas.watch.lastSnapshot"

    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    /// Latest stored snapshot, or nil if none / undecodable (e.g. written by an older app version).
    static func load(from defaults: UserDefaults = sharedDefaults) -> WatchSnapshot? {
        guard let data = defaults.data(forKey: defaultsKey) else { return nil }
        return try? WatchSnapshot.decode(data)
    }

    static func save(_ data: Data, to defaults: UserDefaults = sharedDefaults) {
        defaults.set(data, forKey: defaultsKey)
    }
}
