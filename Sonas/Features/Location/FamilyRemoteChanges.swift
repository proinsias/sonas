@preconcurrency import CloudKit
import Foundation

extension Notification.Name {
    /// Posted when CloudKit says a family location changed. `LocationService` refreshes when it hears this.
    static let familyLocationsDidChange = Notification.Name("sonas.familyLocations.didChange")
}

// MARK: - FamilyRemoteChanges

/// Turns a remote (push) notification from the app delegate into `.familyLocationsDidChange`.
enum FamilyRemoteChanges {
    /// - Returns: True when the push was for the family location subscription.
    @discardableResult
    static func handle(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo),
              notification.subscriptionID == FamilyRecordSchema.subscriptionID else { return false }
        NotificationCenter.default.post(name: .familyLocationsDidChange, object: nil)
        return true
    }

    /// `handle`, and then a fetch of the family that is saved to the cache, for a push that may wake the app in
    /// the background: the app delegate can report a real fetch result before the system suspends the app,
    /// instead of `.newData` before anything was fetched. A running Family panel still refreshes on its own.
    /// - Parameters:
    ///   - store: Where locations are kept. Defaults to the private CloudKit database.
    ///   - cache: Where the fetched family is saved for the menu bar and the next launch.
    /// - Returns: Nil when the push is not for the family subscription, otherwise whether the fetch worked.
    @MainActor
    static func handleFetching(
        _ userInfo: [AnyHashable: Any],
        store: (any FamilyRecordStoring)? = nil,
        cache: (any CacheServiceProtocol)? = nil
    ) async -> Bool? {
        guard handle(userInfo) else { return nil }
        // Creating the container traps in a build without the iCloud entitlement.
        guard store != nil || CloudKitAvailability.isEnabled() else { return false }
        let store = store ?? CloudKitFamilyRecordStore(containerIdentifier: CloudKitAvailability.containerIdentifier)
        let cache: any CacheServiceProtocol = cache ?? CacheService.shared
        do {
            let members = try await store.fetchAll()
            try await cache.saveLocations(members)
            return true
        } catch {
            SonasLogger.error(SonasLogger.location, "FamilyRemoteChanges: fetch after push", error: error)
            return false
        }
    }
}
