import Foundation
import Observation
import WatchConnectivity
import WidgetKit

// MARK: - WatchSnapshotStore

/// Receives `WatchSnapshot`s from the iPhone and keeps the latest one (persisted, so the watch
/// shows the last known state immediately on launch, even with the phone out of reach).
@Observable
@MainActor
final class WatchSnapshotStore: NSObject {
    /// The app's one store. The session has one delegate, and a background launch (no view) needs the store
    /// that the app's view later shows, so both use this.
    static let shared = WatchSnapshotStore()

    private(set) var snapshot: WatchSnapshot?

    private let defaults: UserDefaults
    @ObservationIgnored private var isActivated = false

    /// Persists to the App Group so the complications extension reads the same data.
    init(defaults: UserDefaults = WatchSnapshotStorage.sharedDefaults) {
        self.defaults = defaults
        snapshot = WatchSnapshotStorage.load(from: defaults)
        super.init()
    }

    /// Starts listening to the iPhone. Call at launch; later calls do nothing.
    func activate() {
        guard WCSession.isSupported(), !isActivated else { return }
        isActivated = true
        WCSession.default.delegate = self
        WCSession.default.activate()
        // A context that arrived while the app wasn't running may already be here; if activation hasn't
        // finished yet, `activationDidComplete` applies it.
        applyReceivedContext()
    }

    /// Keeps a background launch for WatchConnectivity going until the session is active and nothing is
    /// pending, then saves what arrived. Stops early when `timeout` passes or the background task is cancelled
    /// (a cancelled sleep returns at once, so the loop checks for that instead of spinning).
    func receivePending(timeout: Duration = .seconds(15)) async {
        activate()
        guard WCSession.isSupported() else { return }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while WCSession.default.activationState != .activated || WCSession.default.hasContentPending {
            guard !Task.isCancelled, clock.now < deadline else { break }
            try? await Task.sleep(for: .milliseconds(200))
        }
        // The delegate hands the context over through a main-actor hop that may not have run yet.
        applyReceivedContext()
    }

    private func applyReceivedContext() {
        apply(context: WCSession.default.receivedApplicationContext)
    }

    fileprivate func apply(context: [String: Any]) {
        guard let data = context[WatchSnapshot.contextKey] as? Data,
              let decoded = try? WatchSnapshot.decode(data),
              // Applied more than once per delivery now (delegate, activation, background task); reload once.
              decoded != snapshot
        else { return }
        snapshot = decoded
        WatchSnapshotStorage.save(data, to: defaults)
        // Ask the system to refresh every complication on the watch face with the new data.
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - WCSessionDelegate

extension WatchSnapshotStore: WCSessionDelegate {
    nonisolated func session(
        _: WCSession, activationDidCompleteWith state: WCSessionActivationState, error _: Error?
    ) {
        // `receivedApplicationContext` is only reliable once the session is active.
        guard state == .activated else { return }
        Task { @MainActor in
            self.applyReceivedContext()
        }
    }

    nonisolated func session(_: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        // Only the Data crosses the actor boundary (the dictionary itself is not Sendable).
        guard let data = applicationContext[WatchSnapshot.contextKey] as? Data else { return }
        Task { @MainActor in
            self.apply(context: [WatchSnapshot.contextKey: data])
        }
    }
}
