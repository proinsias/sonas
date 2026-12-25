import Foundation
import Security

// MARK: - SharedKeychain

/// Minimal wrapper around the Security framework for the few secrets Sonas keeps
/// (Todoist token, Google refresh token).
///
/// Items are stored **iCloud-Keychain-synchronizable** *and* in a **shared keychain access group**.
/// Both are required for a secret entered once on the iPhone to reach the Apple TV:
///
/// - `kSecAttrSynchronizable` makes the item sync between devices signed into the same Apple ID.
/// - Synchronizable items only sync between apps in the *same access group*. The iOS, Mac and tvOS
///   apps have different bundle identifiers (so different default groups); without a common group
///   the item would sync to the TV but be invisible to the TV app.
///
/// The group's full name (`<TeamID>.<bundle prefix>.sonas.shared`) is injected into each target's
/// Info.plist as `SonasKeychainGroup` (see `project.yml.template`), so no Team ID is hard-coded.
///
/// If the group or the synchronizable attribute is refused (an unsigned test host without keychain
/// entitlements, or a signed-out device) we fall back to a plain device-local item so the secret
/// still persists for the current app.
enum SharedKeychain {
    private static let account = "sonas"

    /// Readable once the device has been unlocked after a restart, so the background refresh can use the
    /// Todoist and Google tokens while the phone is locked. The default (`WhenUnlocked`) made those reads
    /// fail in the background. A synchronizable item can't be `ThisDeviceOnly`, so this is the strictest
    /// level that allows both iCloud sync and background use.
    private static let accessibility = kSecAttrAccessibleAfterFirstUnlock as String

    /// Resolved access group, or nil when the build has no group configured (tests, unsigned builds).
    static var accessGroup: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "SonasKeychainGroup") as? String,
              !value.isEmpty,
              !value.contains("$(") // unexpanded build variable
        else { return nil }
        return value
    }

    /// Saves `value` for `service`; `nil` deletes every copy (local and synchronizable).
    ///
    /// An existing item is updated in place. Saving used to delete every copy and then add a new one, so a
    /// reader in between found nothing, and if every add then failed the secret was gone.
    static func save(_ value: String?, service: String) {
        guard let value else {
            deleteAll(service: service)
            return
        }

        let data = Data(value.utf8)
        // Preferred: shared group + synchronizable. Then progressively weaker fallbacks.
        let attempts: [(group: String?, synchronizable: Bool)] = [
            (accessGroup, true),
            (nil, true),
            (nil, false)
        ]
        for attempt in attempts {
            let query = baseQuery(service: service, group: attempt.group, synchronizable: attempt.synchronizable)
            guard write(data, to: query) else { continue }
            // A device-local copy from a save made while signed out of iCloud would otherwise shadow the
            // synchronizable one in `load` (which matches either). Group items are always synchronizable, so
            // this never touches the copy just written.
            if attempt.synchronizable {
                SecItemDelete(baseQuery(service: service, group: nil, synchronizable: false) as CFDictionary)
            }
            return
        }
    }

    /// Updates the item `query` matches, or adds it when there is none. False when this form is refused here.
    private static func write(_ data: Data, to query: [String: Any]) -> Bool {
        let update: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: accessibility]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return true }
        // Anything but "not there" means this form is refused (no group entitlement, signed out of iCloud).
        guard status == errSecItemNotFound else { return false }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = accessibility
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    /// Removes every copy of `service`: any group this app can see, local or synchronizable.
    private static func deleteAll(service: String) {
        let any = kSecAttrSynchronizableAny
        SecItemDelete(baseQuery(service: service, group: nil, synchronizable: any) as CFDictionary)
        if let group = accessGroup {
            SecItemDelete(baseQuery(service: service, group: group, synchronizable: any) as CFDictionary)
        }
    }

    /// Services already re-saved this launch (one-time migration of items stored by earlier
    /// versions without the shared group). Guarded by `migrationLock`: `load` is called from the
    /// main actor and from the Google and Spotify token actors at the same time.
    nonisolated(unsafe) private static var migrated: Set<String> = []
    private static let migrationLock = NSLock()

    /// Returns the stored value for `service`, searching the shared group first and then any
    /// copy this app can see.
    static func load(service: String) -> String? {
        var found: StoredItem?
        var foundInSharedGroup = false
        if let group = accessGroup {
            found = read(baseQuery(service: service, group: group, synchronizable: kSecAttrSynchronizableAny))
            foundInSharedGroup = found != nil
        }
        if found == nil {
            found = read(baseQuery(service: service, group: nil, synchronizable: kSecAttrSynchronizableAny))
        }
        guard let found else { return nil }
        // Re-save once so legacy items move into the shared, synchronizable form with today's accessibility.
        // An item already in that form needs no move: re-saving it on every launch re-synced it each time.
        let needsMove = !foundInSharedGroup || found.accessibility != accessibility
        if needsMove, migrationLock.withLock({ migrated.insert(service).inserted }) {
            save(found.value, service: service)
        }
        return found.value
    }

    // MARK: Private

    private static func baseQuery(service: String, group: String?, synchronizable: Any) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: synchronizable
        ]
        if let group {
            query[kSecAttrAccessGroup as String] = group
            #if os(macOS)
                // Access groups and iCloud sync only exist in the data-protection keychain on macOS.
                query[kSecUseDataProtectionKeychain as String] = true
            #endif
        }
        return query
    }

    /// A stored secret and the accessibility it was saved with.
    private struct StoredItem {
        let value: String
        let accessibility: String?
    }

    private static func read(_ base: [String: Any]) -> StoredItem? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let attributes = result as? [String: Any],
              let data = attributes[kSecValueData as String] as? Data,
              let value = String(data: data, encoding: .utf8)
        else { return nil }
        return StoredItem(value: value, accessibility: attributes[kSecAttrAccessible as String] as? String)
    }
}
