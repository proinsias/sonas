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

        private override init() {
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
            flush()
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
                .task { push() }
        }

        private func push() {
            // At launch the view models are still empty; sending that would replace the watch's last
            // good snapshot with nothing. Wait until there is at least some location or weather data.
            guard !locationVM.members.isEmpty || weatherVM.snapshot != nil else { return }
            WatchSync.shared.send(
                WatchSnapshot.make(
                    members: locationVM.members,
                    events: eventsVM.events,
                    weather: weatherVM.snapshot,
                    useFahrenheit: AppConfiguration.shared.useFahrenheit
                )
            )
        }
    }

    extension View {
        /// Mirrors the dashboard's location, calendar and weather state to the Apple Watch.
        func syncsToWatch(locationVM: LocationViewModel, eventsVM: EventsViewModel, weatherVM: WeatherViewModel)
            -> some View
        {
            modifier(SyncsToWatch(locationVM: locationVM, eventsVM: eventsVM, weatherVM: weatherVM))
        }
    }
#else
    extension View {
        /// No Apple Watch pairing on this platform.
        func syncsToWatch(locationVM _: LocationViewModel, eventsVM _: EventsViewModel, weatherVM _: WeatherViewModel)
            -> some View
        {
            self
        }
    }
#endif
