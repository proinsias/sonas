import AppKit

// MARK: - MacAppDelegate

/// Receives the CloudKit push that says a family location changed, and turns it into a refresh.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        // Without the iCloud entitlement there is nothing to register for.
        if CloudKitAvailability.isEnabled() {
            NSApplication.shared.registerForRemoteNotifications()
        }
    }

    func application(_: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        FamilyRemoteChanges.handle(userInfo)
    }
}
