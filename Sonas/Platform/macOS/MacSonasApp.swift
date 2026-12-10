import SwiftUI
import UserNotifications

@main
struct MacSonasApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @State private var menuBarState = MenuBarState()
    @Environment(\.openWindow) private var openWindow

    init() {
        Task {
            await MacNotificationService.shared.register()
        }
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            MacShell()
                .sonasAppearance()
                .environment(menuBarState)
                .accessibilityIdentifier("main")
                .onReceive(NotificationCenter.default.publisher(for: .sonasWindowOpenRequested)) { _ in
                    openWindow(id: "main")
                }
        }
        .defaultSize(width: 1200, height: 800)
        .windowResizability(.contentMinSize)
        .commands {
            MacSonasCommands()
        }

        MenuBarExtra("Sonas", systemImage: "house.fill") {
            MacMenuBarPopoverView()
                .environment(menuBarState)
                .sonasAppearance()
        }
        .menuBarExtraStyle(.window)
    }
}
