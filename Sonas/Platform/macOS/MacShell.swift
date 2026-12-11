import SwiftUI

/// The Mac window content: the shared `SonasRootView` plus Mac-only chrome (offline banner driven
/// by the network monitor and a sensible minimum window size).
struct MacShell: View {
    let models: AppViewModels
    @Environment(MenuBarState.self) private var menuBarState

    var body: some View {
        SonasRootView(
            offline: menuBarState.isOffline ? OfflineStatus(lastUpdated: menuBarState.lastUpdated) : nil,
            models: models
        )
        .frame(minWidth: 900, minHeight: 600)
        // A clicked notification names a section. If the window had to be opened first, it is delivered
        // when the window appears; if it was already open, when the open request arrives.
        .onAppear { PendingNavigation.deliver() }
        .onReceive(NotificationCenter.default.publisher(for: .sonasWindowOpenRequested)) { _ in
            PendingNavigation.deliver()
        }
    }
}
