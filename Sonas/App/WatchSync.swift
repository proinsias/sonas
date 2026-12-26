import SwiftUI

#if os(iOS)
    import WatchConnectivity

    // MARK: - WatchSync

    /// Pushes the latest `WatchSnapshot` to the paired Apple Watch.
    ///
    /// Uses `updateApplicationContext`, which keeps only the most recent value and delivers it
    /// opportunistically; that is the right model for "latest dashboard state".
    final class WatchSync: NSObject, WCSessionDelegate, @unchecked Sendable {
        static let shared = WatchSync()

        private let lock = NSLock()
        private var pending: Data?

        override private init() {
            super.init()
            guard WCSession.isSupported() else { return }
            WCSession.default.delegate = self
            WCSession.default.activate()
        }

        /// Queues `snapshot` and sends it as soon as the session is active and a watch app is installed.
        func send(_ snapshot: WatchSnapshot) {
            guard WCSession.isSupported(), let data = try? snapshot.encoded() else { return }
            lock.lock()
            pending = data
            lock.unlock()
            // Kept on this device too: a background launch builds on it before WatchConnectivity has activated.
            UserDefaults.standard.set(data, forKey: Self.lastSentKey)
            flush()
        }

        /// Sends new events and weather on top of the last snapshot sent, keeping its family list.
        /// For the background refresh, where only events and weather can be fetched.
        /// `events` nil (the calendar fetch failed) keeps the agenda the watch already has.
        func sendRefresh(events: [CalendarEvent]?, weather: WeatherSnapshot?) {
            let base = lastSent
                ?? WatchSnapshot(members: [], events: [], weather: nil, useFahrenheit: false, updatedAt: .now)
            let next = base.refreshed(
                events: events, weather: weather, useFahrenheit: AppConfiguration.shared.useFahrenheit
            )
            guard next.hasContent else { return }
            send(next)
        }

        /// Waits until the session has activated and anything queued has been handed to WatchConnectivity, or
        /// until `timeout` passes or the calling task is cancelled.
        ///
        /// For the background refresh: in a cold background launch the session is still activating when the
        /// snapshot is queued, and completing the task straight away let iOS suspend the app before the
        /// snapshot ever left it. Once `updateApplicationContext` has it, the system delivers it on its own.
        func deliverPending(timeout: Duration = .seconds(5)) async {
            guard WCSession.isSupported() else { return }
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: timeout)
            while WCSession.default.activationState != .activated, clock.now < deadline, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
            // The delegate's own flush may not have run yet; flushing twice sends nothing twice.
            flush()
        }

        private static let lastSentKey = "sonas.watch.lastSentSnapshot"

        /// The snapshot most recently handed to WatchConnectivity, if any. This device's own copy comes first:
        /// in a background launch `applicationContext` is read straight after `activate()`, before the session
        /// is active, and an empty read sent the watch a snapshot with no family.
        var lastSent: WatchSnapshot? {
            guard WCSession.isSupported(),
                  let data = UserDefaults.standard.data(forKey: Self.lastSentKey)
                  ?? (WCSession.default.applicationContext[WatchSnapshot.contextKey] as? Data)
            else { return nil }
            return try? WatchSnapshot.decode(data)
        }

        private func flush() {
            let session = WCSession.default
            guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
            lock.lock()
            let data = pending
            pending = nil
            lock.unlock()
            guard let data else { return }
            do {
                try session.updateApplicationContext([WatchSnapshot.contextKey: data])
            } catch {
                SonasLogger.error(SonasLogger.app, "WatchSync: updateApplicationContext failed", error: error)
            }
        }

        // MARK: WCSessionDelegate

        func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: Error?) {
            flush()
        }

        func sessionDidBecomeInactive(_: WCSession) {}

        func sessionDidDeactivate(_ session: WCSession) {
            // Required after switching watches; reactivate so we keep syncing.
            session.activate()
        }

        func sessionWatchStateDidChange(_: WCSession) {
            flush()
        }
    }

    // MARK: - View modifier

    private struct SyncsToWatch: ViewModifier {
        let locationVM: LocationViewModel
        let eventsVM: EventsViewModel
        let weatherVM: WeatherViewModel

        func body(content: Content) -> some View {
            content
                .onChange(of: locationVM.members) { _, _ in push() }
                .onChange(of: eventsVM.events) { _, _ in push() }
                .onChange(of: weatherVM.snapshot) { _, _ in push() }
                // A load that ends with the same (empty) list as before changes no list, but does make it known.
                .onChange(of: locationVM.isLoading) { _, _ in push() }
                .onChange(of: eventsVM.lastUpdated) { _, _ in push() }
                .onChange(of: AppConfiguration.shared.useFahrenheit) { _, _ in push() }
                .task { push() }
        }

        /// True once the family list on screen is a real answer: some members, or a load that finished
        /// without an error. Before that (still loading, CloudKit unreachable) an empty list means "unknown".
        private var membersKnown: Bool {
            !locationVM.members.isEmpty || (!locationVM.isLoading && locationVM.error == nil)
        }

        private func push() {
            // At launch cached weather arrives at once, while the family and the events still need the network.
            // Sending their empty lists replaced the watch's family and agenda with nothing, marked fresh, and a
            // load that then failed left it so. What isn't known yet is carried over from the last snapshot sent.
            let snapshot = WatchSnapshot.make(
                members: locationVM.members,
                events: eventsVM.events,
                weather: weatherVM.snapshot,
                useFahrenheit: AppConfiguration.shared.useFahrenheit
            )
            .carryingOver(
                from: WatchSync.shared.lastSent,
                membersKnown: membersKnown,
                // Set only by a successful fetch, so an empty agenda after one is a real "nothing scheduled".
                eventsKnown: eventsVM.lastUpdated != nil
            )
            // Sending an empty snapshot would replace the watch's last good one with nothing.
            guard snapshot.hasContent else { return }
            WatchSync.shared.send(snapshot)
        }
    }

    extension View {
        /// Mirrors the dashboard's location, calendar and weather state to the Apple Watch.
        func syncsToWatch(locationVM: LocationViewModel, eventsVM: EventsViewModel, weatherVM: WeatherViewModel)
            -> some View {
            modifier(SyncsToWatch(locationVM: locationVM, eventsVM: eventsVM, weatherVM: weatherVM))
        }
    }
#else
    extension View {
        /// No Apple Watch pairing on this platform.
        func syncsToWatch(locationVM _: LocationViewModel, eventsVM _: EventsViewModel, weatherVM _: WeatherViewModel)
            -> some View {
            self
        }
    }
#endif
