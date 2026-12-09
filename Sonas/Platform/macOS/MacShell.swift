import SwiftUI

/// The Mac window content: the shared `SonasRootView` plus Mac-only chrome (offline banner driven
/// by the network monitor and a sensible minimum window size).
struct MacShell: View {
    @Environment(MenuBarState.self) private var menuBarState

    var body: some View {
        SonasRootView(
            offline: menuBarState.isOffline ? OfflineStatus(lastUpdated: menuBarState.lastUpdated) : nil
        )
        .frame(minWidth: 900, minHeight: 600)
    }
}
