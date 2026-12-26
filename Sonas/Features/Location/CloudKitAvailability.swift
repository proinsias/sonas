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

    /// Bundle ID endings of the apps that share the iOS app's container: the Mac and Apple TV apps are the iOS
    /// bundle ID plus one of these (see `PRODUCT_BUNDLE_IDENTIFIER` in project.yml.template).
    private static let platformSuffixes = [".mac", ".tv"]

    /// The one CloudKit container every Sonas app uses: the iOS app's, `iCloud.<iOS bundle ID>`.
    ///
    /// Family locations live in this container's private database, so each platform has to name the same one,
    /// or the Mac and Apple TV would each read a database that only they write to. Every app's iCloud
    /// entitlement must list this container.
    static var containerIdentifier: String {
        containerIdentifier(forBundleIdentifier: Bundle.main.bundleIdentifier)
    }

    /// - Parameter bundleIdentifier: The running app's bundle ID; tests pass their own.
    /// - Returns: `iCloud.` followed by the bundle ID without its `.mac` or `.tv` ending.
    static func containerIdentifier(forBundleIdentifier bundleIdentifier: String?) -> String {
        let bundleID = bundleIdentifier ?? "com.example.sonas"
        let suffix = platformSuffixes.first { bundleID.hasSuffix($0) }
        let iOSBundleID = suffix.map { String(bundleID.dropLast($0.count)) } ?? bundleID
        return "iCloud.\(iOSBundleID)"
    }
}
