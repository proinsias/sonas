import Foundation
import Observation
import WatchConnectivity

// MARK: - WatchSnapshotStore

/// Receives `WatchSnapshot`s from the iPhone and keeps the latest one (persisted, so the watch
/// shows the last known state immediately on launch, even with the phone out of reach).
@Observable
@MainActor
final class WatchSnapshotStore: NSObject {
    private(set) var snapshot: WatchSnapshot?

    private let defaults: UserDefaults
    private static let defaultsKey = "sonas.watch.lastSnapshot"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.defaultsKey) {
            snapshot = try? WatchSnapshot.decode(data)
        }
        super.init()
    }

    /// Starts listening to the iPhone. Call once at launch.
    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        // A context delivered while the app wasn't running is available immediately.
        apply(context: WCSession.default.receivedApplicationContext)
    }

    fileprivate func apply(context: [String: Any]) {
        guard let data = context[WatchSnapshot.contextKey] as? Data,
              let decoded = try? WatchSnapshot.decode(data)
        else { return }
        snapshot = decoded
        defaults.set(data, forKey: Self.defaultsKey)
    }
}

// MARK: - WCSessionDelegate

extension WatchSnapshotStore: WCSessionDelegate {
    nonisolated func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: Error?) {}

    nonisolated func session(_: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        // Only the Data crosses the actor boundary (the dictionary itself is not Sendable).
        guard let data = applicationContext[WatchSnapshot.contextKey] as? Data else { return }
        Task { @MainActor in
            self.apply(context: [WatchSnapshot.contextKey: data])
        }
    }
}
