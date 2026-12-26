import SwiftUI

// MARK: - WatchSonasApp

// Entry point for the watchOS target (WatchSonas). Data comes from the paired iPhone.

@main
struct WatchSonasApp: App {
    @State private var store = WatchSnapshotStore.shared

    init() {
        // Activated at launch, not in onAppear: a background launch that delivers new iPhone data shows no view,
        // and without an active session the complications kept the old snapshot until the app was opened.
        WatchSnapshotStore.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            WatchDashboardView(snapshot: store.snapshot)
        }
        // watchOS launches the app in the background to hand over what the iPhone sent. Keep that launch alive
        // until the snapshot is saved where the complications read it.
        .backgroundTask(.watchConnectivity) {
            await WatchSnapshotStore.shared.receivePending()
        }
    }
}
