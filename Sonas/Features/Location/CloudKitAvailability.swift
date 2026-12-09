import Foundation

// MARK: - CloudKitAvailability

/// Whether this build may use CloudKit.
///
/// `CKContainer(identifier:)` traps when the app lacks the iCloud entitlement, and the error
/// cannot be caught. `project.yml.template` leaves that entitlement off until there is a paid
/// Apple Developer account, so CloudKit is opt-in: set `SonasCloudKitEnabled` to true in the
/// target's Info.plist together with the iCloud entitlement. A missing key means off.
enum CloudKitAvailability {
    static let infoKey = "SonasCloudKitEnabled"

    /// - Parameter info: The Info.plist dictionary; tests pass their own.
    static func isEnabled(info: [String: Any]? = Bundle.main.infoDictionary) -> Bool {
        info?[infoKey] as? Bool ?? false
    }
}
