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
}
