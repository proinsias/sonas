import AppKit

// MARK: - MacAppDelegate

/// Receives the CloudKit push that says a family location changed, and turns it into a refresh. It also owns
/// the app's view models, so that quitting can send a task completion that is still in its undo window.
@MainActor
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    /// The one set of view models for the dashboard window, the Settings window and the menu bar.
    let models = AppViewModels()

    /// How long quitting waits for a pending Todoist completion before giving up on it.
    private static let quitFlushLimit: Duration = .seconds(5)

    func applicationDidFinishLaunching(_: Notification) {
        // Without the iCloud entitlement there is nothing to register for.
        if CloudKitAvailability.isEnabled() {
            NSApplication.shared.registerForRemoteNotifications()
        }
    }

    func application(_: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        FamilyRemoteChanges.handle(userInfo)
    }

    /// Without this, a build missing the aps-environment entitlement never hears about family changes and
    /// nothing says why.
    func application(_: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        SonasLogger.error(SonasLogger.app, "Remote notification registration failed", error: error)
    }

    /// Quitting inside the 5-second undo window used to drop the completion: the window's scene-phase change
    /// that sends it comes too late, or not at all, on Cmd-Q. Send it first, for at most `quitFlushLimit`.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let tasks = models.existingTasks, tasks.pendingUndo != nil else { return .terminateNow }
        let limit = Self.quitFlushLimit
        Task {
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await tasks.flushPendingCompletion() }
                group.addTask { try? await Task.sleep(for: limit) }
                await group.next()
                group.cancelAll()
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
