import Foundation

extension Notification.Name {
    /// Posted by the Mac's View menu (Refresh All, ⌘R) to refresh every dashboard panel. On iPhone and iPad the
    /// command goes to the focused window through `SonasSceneCommands` instead, so only the Mac posts this.
    static let sonasRefreshRequested = Notification.Name("sonasRefreshRequested")

    /// Asks the window to open app settings. Nothing posts it now: ⌘, goes through `SonasSceneCommands` on iPhone
    /// and iPad, and the Mac has its own Settings window. `SonasRootView` and `SonasShell` still listen for it.
    static let sonasSettingsRequested = Notification.Name("sonasSettingsRequested")

    /// Posted by the Mac's View menu (⌘1 to ⌘7) and by a clicked Mac notification to show a section.
    /// The `object` of the notification is the target `AppSection`.
    static let sonasNavigationRequested = Notification.Name("sonasNavigationRequested")

    /// Posted by MacNotificationService to trigger window open + navigation on macOS.
    static let sonasWindowOpenRequested = Notification.Name("sonasWindowOpenRequested")
}
