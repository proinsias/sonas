@preconcurrency import CloudKit
import Foundation

extension Notification.Name {
    /// Posted when CloudKit says a family location changed. `LocationService` refreshes when it hears this.
    static let familyLocationsDidChange = Notification.Name("sonas.familyLocations.didChange")
}

// MARK: - FamilyPushOutcome

/// What came of a remote notification handed to `FamilyRemoteChanges.handleFetching`.
enum FamilyPushOutcome: Equatable {
    /// The push was not for the family location subscription.
    case notFamily
    /// The family was fetched and saved to the cache.
    case fetched
    /// The push was for the family, but CloudKit is off or the fetch or save failed.
    case failed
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
    /// - Returns: `.notFamily` when the push is not for the family subscription, otherwise whether the fetch
    ///   worked.
    @MainActor
    static func handleFetching(
        _ userInfo: [AnyHashable: Any],
        store: (any FamilyRecordStoring)? = nil,
        cache: (any CacheServiceProtocol)? = nil
    ) async -> FamilyPushOutcome {
        guard handle(userInfo) else { return .notFamily }
        // Creating the container traps in a build without the iCloud entitlement.
        guard store != nil || CloudKitAvailability.isEnabled() else { return .failed }
        let store = store ?? CloudKitFamilyRecordStore(containerIdentifier: CloudKitAvailability.containerIdentifier)
        let cache: any CacheServiceProtocol = cache ?? CacheService.shared
        do {
            let members = try await store.fetchAll()
            try await cache.saveLocations(members)
            return .fetched
        } catch {
            SonasLogger.error(SonasLogger.location, "FamilyRemoteChanges: fetch after push", error: error)
            return .failed
        }
    }
}
