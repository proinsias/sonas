import Foundation
import OSLog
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

    /// Callers read nil as "nothing stored", so a refused read or a lost write would otherwise leave no trace.
    /// `os.Logger` rather than `SonasLogger`: the share extension compiles this file without the logging module.
    /// Only the service name and the status are logged, never the value.
    private static let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.example.sonas",
        category: "keychain"
    )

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
        save(value, service: service, in: SystemKeychain(), group: accessGroup)
    }

    /// Returns the stored value for `service`, searching the shared group first and then any
    /// copy this app can see.
    static func load(service: String) -> String? {
        load(service: service, in: SystemKeychain(), group: accessGroup)
    }

    /// `save(_:service:)` against `keychain`, with `group` as the shared access group.
    static func save(_ value: String?, service: String, in keychain: some KeychainCalls, group: String?) {
        guard let value else {
            deleteAll(service: service, in: keychain, group: group)
            return
        }

        let data = Data(value.utf8)
        // Preferred: shared group + synchronizable. Then progressively weaker fallbacks.
        let attempts: [(group: String?, synchronizable: Bool)] = [
            (group, true),
            (nil, true),
            (nil, false)
        ]
        var statuses: [OSStatus] = []
        for attempt in attempts {
            let query = baseQuery(service: service, group: attempt.group, synchronizable: attempt.synchronizable)
            let status = write(data, to: query, in: keychain)
            guard status == errSecSuccess else {
                statuses.append(status)
                continue
            }
            // A device-local copy from a save made while signed out of iCloud would otherwise shadow the
            // synchronizable one in `load` (which matches either). Group items are always synchronizable, so
            // this never touches the copy just written.
            if attempt.synchronizable {
                let local = baseQuery(service: service, group: nil, synchronizable: false)
                logIfUnexpected(keychain.delete(local), "removing the device-local copy", service: service)
            }
            return
        }
        // Every form was refused: the caller still sees the old value (or none) with no other sign of it.
        let codes = statuses.map { String($0) }.joined(separator: ", ")
        log.error(
            "Keychain save for \(service, privacy: .public) failed in every form (OSStatus \(codes, privacy: .public))"
        )
    }

    /// `load(service:)` against `keychain`, with `group` as the shared access group.
    static func load(service: String, in keychain: some KeychainCalls, group: String?) -> String? {
        var found: StoredItem?
        var foundInSharedGroup = false
        let any = kSecAttrSynchronizableAny
        if let group {
            found = read(baseQuery(service: service, group: group, synchronizable: any), in: keychain)
            foundInSharedGroup = found != nil
        }
        if found == nil {
            found = read(baseQuery(service: service, group: nil, synchronizable: any), in: keychain)
        }
        guard let found else { return nil }
        // Re-save once so legacy items move into the shared, synchronizable form with today's accessibility.
        // An item already in that form needs no move: re-saving it on every launch re-synced it each time.
        let needsMove = !foundInSharedGroup || found.accessibility != accessibility
        if needsMove, migrationLock.withLock({ migrated.insert(service).inserted }) {
            save(found.value, service: service, in: keychain, group: group)
        }
        return found.value
    }

    /// True for a status that is neither success nor "no such item": the keychain refused the call (locked before
    /// first unlock, missing entitlement, damaged item). Callers can't tell that apart from "nothing stored", so
    /// these are the statuses worth a log line.
    static func isUnexpected(_ status: OSStatus) -> Bool {
        status != errSecSuccess && status != errSecItemNotFound
    }

    /// Updates the item `query` matches, or adds it when there is none. Any status other than `errSecSuccess`
    /// means this form is refused here (no group entitlement, signed out of iCloud).
    private static func write(_ data: Data, to query: [String: Any], in keychain: some KeychainCalls) -> OSStatus {
        let update: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: accessibility]
        let status = keychain.update(query, with: update)
        guard status == errSecItemNotFound else { return status }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = accessibility
        return keychain.add(add)
    }

    /// Removes every copy of `service`: any group this app can see, local or synchronizable.
    private static func deleteAll(service: String, in keychain: some KeychainCalls, group: String?) {
        let any = kSecAttrSynchronizableAny
        logIfUnexpected(
            keychain.delete(baseQuery(service: service, group: nil, synchronizable: any)),
            "deleting",
            service: service
        )
        if let group {
            logIfUnexpected(
                keychain.delete(baseQuery(service: service, group: group, synchronizable: any)),
                "deleting the shared-group copy",
                service: service
            )
        }
    }

    /// Services already re-saved this launch (one-time migration of items stored by earlier
    /// versions without the shared group). Guarded by `migrationLock`: `load` is called from the
    /// main actor and from the Google and Spotify token actors at the same time.
    nonisolated(unsafe) private static var migrated: Set<String> = []
    private static let migrationLock = NSLock()

    // MARK: Private

    private static func logIfUnexpected(_ status: OSStatus, _ action: String, service: String) {
        guard isUnexpected(status) else { return }
        log.error("Keychain \(action, privacy: .public) for \(service, privacy: .public) failed (OSStatus \(status))")
    }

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

    private static func read(_ base: [String: Any], in keychain: some KeychainCalls) -> StoredItem? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = keychain.copyMatching(query, result: &result)
        guard status == errSecSuccess else {
            // Still nil to the caller, as before; the log is what tells a refused read from an empty one.
            let service = base[kSecAttrService as String] as? String ?? "?"
            logIfUnexpected(status, "read", service: service)
            return nil
        }
        guard let attributes = result as? [String: Any],
              let data = attributes[kSecValueData as String] as? Data,
              let value = String(data: data, encoding: .utf8)
        else {
            let service = base[kSecAttrService as String] as? String ?? "?"
            log.error("Keychain item for \(service, privacy: .public) is not UTF-8 text; treating it as absent")
            return nil
        }
        return StoredItem(value: value, accessibility: attributes[kSecAttrAccessible as String] as? String)
    }
}

// MARK: - KeychainCalls

/// The four Security calls `SharedKeychain` makes. Production uses `SystemKeychain`; tests pass an in-memory
/// keychain, so the fallback chain, the local-copy cleanup and the migration run without a real keychain.
protocol KeychainCalls {
    /// `SecItemCopyMatching`.
    func copyMatching(_ query: [String: Any], result: inout AnyObject?) -> OSStatus
    /// `SecItemAdd`, without returning the new item.
    func add(_ attributes: [String: Any]) -> OSStatus
    /// `SecItemUpdate`.
    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus
    /// `SecItemDelete`.
    func delete(_ query: [String: Any]) -> OSStatus
}

/// The device's keychain.
struct SystemKeychain: KeychainCalls {
    func copyMatching(_ query: [String: Any], result: inout AnyObject?) -> OSStatus {
        SecItemCopyMatching(query as CFDictionary, &result)
    }

    func add(_ attributes: [String: Any]) -> OSStatus {
        SecItemAdd(attributes as CFDictionary, nil)
    }

    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        SecItemDelete(query as CFDictionary)
    }
}
