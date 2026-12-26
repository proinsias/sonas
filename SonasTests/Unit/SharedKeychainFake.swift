import Foundation
import Security
@testable import Sonas

// MARK: - FakeKeychain

/// An in-memory keychain for `SharedKeychain`'s tests. It keeps one item per (service, group, synchronizable) and
/// matches queries the way the Security framework does for the attributes `SharedKeychain` sets. It can refuse a
/// group (a build without the entitlement), refuse synchronizable items (signed out of iCloud) or fail every read
/// (a locked device), so the fallbacks run without touching a real keychain.
final class FakeKeychain: KeychainCalls {
    struct Item: Equatable {
        var service: String
        var group: String
        var synchronizable: Bool
        var data: Data
        var accessibility: String
    }

    /// Where an item added without an access group lands: the app's default group.
    static let defaultGroup = "default"

    private(set) var items: [Item] = []
    /// Adds and updates, whether or not they succeeded.
    private(set) var writeCount = 0
    var refusedGroups: Set<String> = []
    var refusesSynchronizable = false
    /// When set, every read fails with this status.
    var readStatus: OSStatus?

    /// Stores an item directly, as an earlier version of the app (or another device) would have left it.
    func seed(service: String, group: String, synchronizable: Bool, data: Data, accessibility: String) {
        items.append(Item(
            service: service, group: group, synchronizable: synchronizable, data: data, accessibility: accessibility
        ))
    }

    func copyMatching(_ query: [String: Any], result: inout AnyObject?) -> OSStatus {
        if let readStatus { return readStatus }
        guard let item = items.first(where: { matches($0, query) }) else { return errSecItemNotFound }
        let attributes: [String: Any] = [
            kSecValueData as String: item.data,
            kSecAttrAccessible as String: item.accessibility
        ]
        result = attributes as AnyObject
        return errSecSuccess
    }

    func add(_ attributes: [String: Any]) -> OSStatus {
        writeCount += 1
        if let refusal = refusal(for: attributes) { return refusal }
        let group = attributes[kSecAttrAccessGroup as String] as? String ?? Self.defaultGroup
        let synchronizable = attributes[kSecAttrSynchronizable as String] as? Bool ?? false
        guard let service = attributes[kSecAttrService as String] as? String,
              let data = attributes[kSecValueData as String] as? Data,
              let accessibility = attributes[kSecAttrAccessible as String] as? String
        else { return errSecParam }
        let duplicate = items.contains {
            $0.service == service && $0.group == group && $0.synchronizable == synchronizable
        }
        guard !duplicate else { return errSecDuplicateItem }
        seed(service: service, group: group, synchronizable: synchronizable, data: data, accessibility: accessibility)
        return errSecSuccess
    }

    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus {
        writeCount += 1
        if let refusal = refusal(for: query) { return refusal }
        let matching = items.indices.filter { matches(items[$0], query) }
        guard !matching.isEmpty else { return errSecItemNotFound }
        for index in matching {
            if let data = attributes[kSecValueData as String] as? Data {
                items[index].data = data
            }
            if let accessibility = attributes[kSecAttrAccessible as String] as? String {
                items[index].accessibility = accessibility
            }
        }
        return errSecSuccess
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        let countBefore = items.count
        items.removeAll { matches($0, query) }
        return items.count < countBefore ? errSecSuccess : errSecItemNotFound
    }

    private func refusal(for query: [String: Any]) -> OSStatus? {
        if let group = query[kSecAttrAccessGroup as String] as? String, refusedGroups.contains(group) {
            return errSecMissingEntitlement
        }
        if refusesSynchronizable, query[kSecAttrSynchronizable as String] as? Bool == true {
            return errSecNotAvailable
        }
        return nil
    }

    /// No group in the query matches every group, as for an app that can see several. `kSecAttrSynchronizableAny`
    /// is a string, not a Bool, so it matches both forms.
    private func matches(_ item: Item, _ query: [String: Any]) -> Bool {
        guard item.service == query[kSecAttrService as String] as? String else { return false }
        if let group = query[kSecAttrAccessGroup as String] as? String, group != item.group {
            return false
        }
        if let synchronizable = query[kSecAttrSynchronizable as String] as? Bool,
           synchronizable != item.synchronizable {
            return false
        }
        return true
    }
}
