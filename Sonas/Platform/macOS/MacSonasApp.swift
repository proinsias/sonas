@preconcurrency import GoogleSignIn
import SwiftUI
import UserNotifications

@main
struct MacSonasApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @State private var menuBarState = MenuBarState()

    /// One set of view models for the dashboard window and the Settings window. The delegate owns them so
    /// that quitting can reach the tasks view model.
    private var models: AppViewModels {
        appDelegate.models
    }

    init() {
        // Makes the service the notification center's delegate now, before launch finishes, as Apple asks: a
        // click on a notification that launched the app is delivered then, before the Task below has run.
        _ = MacNotificationService.shared
        Task {
            await MacNotificationService.shared.register()
            // Notifications that were on before the switches existed stay on, without a new prompt.
            await NotificationPreferences.adoptExistingPermission(
                in: .shared,
                isAuthorized: MacNotificationService.shared.isAuthorized
            )
        }
    }

    var body: some Scene {
        // One dashboard window. Opening it again brings the existing one forward.
        Window("Sonas", id: "main") {
            MacShell(models: models)
                .sonasAppearance()
                .environment(menuBarState)
                .accessibilityIdentifier("main")
                .fullScreenOnLaunch()
                .onOpenURL { url in
                    // Google OAuth redirect (com.googleusercontent.apps.* scheme)
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
        .defaultSize(width: 1200, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            MacSonasCommands()
        }

        // The standard Mac Settings window; the system gives it the Settings… menu item and ⌘,.
        Settings {
            SettingsView(
                tasksVM: models.tasks,
                eventsVM: models.dashboard.eventsVM,
                nowPlayingVM: models.nowPlaying,
                photoVM: models.photo,
                embedded: true
            )
            .sonasAppearance()
            .frame(minWidth: 520, idealWidth: 560, minHeight: 520, idealHeight: 680)
        }

        MenuBarExtra {
            MacMenuBarPopoverView(models: models)
                .environment(menuBarState)
                .sonasAppearance()
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - MenuBarLabel

/// The menu bar icon. It exists for as long as the app runs, so it is where a clicked notification is heard
/// even when the dashboard window is closed.
private struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Label("Sonas", systemImage: "figure.2.and.child.holdinghands")
            .onReceive(NotificationCenter.default.publisher(for: .sonasWindowOpenRequested)) { _ in
                openWindow(id: "main")
            }
    }
}
