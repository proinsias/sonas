import SwiftUI

// MARK: - WatchSonasApp

// Entry point for the watchOS target (WatchSonas). Data comes from the paired iPhone.

@main
struct WatchSonasApp: App {
    @State private var store = WatchSnapshotStore()

    var body: some Scene {
        WindowGroup {
            WatchDashboardView(snapshot: store.snapshot)
                .onAppear { store.activate() }
        }
    }
}
