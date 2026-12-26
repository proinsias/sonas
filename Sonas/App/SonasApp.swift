@preconcurrency import BackgroundTasks
@preconcurrency import GoogleSignIn
import SwiftData
import SwiftUI

// MARK: - SonasAppDelegate

/// Receives the CloudKit push that says a family location changed, and turns it into a refresh.
final class SonasAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Without the iCloud entitlement there is nothing to register for.
        if CloudKitAvailability.isEnabled() {
            application.registerForRemoteNotifications()
        }
        return true
    }

    /// Fetches the family before answering, so iOS doesn't suspend a background-woken app before the fetch
    /// and the result reports what really happened.
    func application(
        _: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        switch await FamilyRemoteChanges.handleFetching(userInfo) {
        case .notFamily: .noData
        case .fetched: .newData
        case .failed: .failed
        }
    }

    /// Without this, a build missing the aps-environment entitlement never hears about family changes and
    /// nothing says why.
    func application(_: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        SonasLogger.error(SonasLogger.app, "Remote notification registration failed", error: error)
    }
}

// MARK: - SonasApp (T025)

@main
struct SonasApp: App {
    @UIApplicationDelegateAdaptor(SonasAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            SonasRootView()
                .sonasAppearance()
                .onOpenURL { url in
                    // Google OAuth redirect (com.googleusercontent.apps.* scheme)
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
        .commands {
            SonasCommands()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                Self.scheduleBGRefresh()
            }
        }
    }

    // MARK: - Background Tasks

    init() {
        // The launch handler is written in this MainActor-isolated init, and Swift 6 checks that isolation when
        // it is called: on any other queue the process traps. `nil` meant "a default background queue", so every
        // background refresh crashed before it started. `.main` is the queue the handler's isolation expects.
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.sonas.refresh",
            using: .main
        ) { task in
            SonasLogger.app.info("BGAppRefreshTask: handler invoked")
            // Registered on the main queue above, so this holds whatever isolation the closure is given.
            MainActor.assumeIsolated {
                BackgroundRefreshRun(task: task).start()
            }
        }
    }

    /// Fetches weather and tasks into the cache, and sends events and weather to the watch.
    ///
    /// Each source is fetched even when another fails: a WeatherKit outage used to skip the tasks, the watch
    /// and the cache clean-up too. The first failure is rethrown at the end so the task reports it.
    fileprivate static func refreshData() async throws {
        // Mock runs (the scheme's USE_MOCK_* switches) show made-up data and have no WeatherKit entitlement: the
        // background refresh must not fail every time there, nor mix real data into their cache and watch.
        let environment = ProcessInfo.processInfo.environment
        var firstFailure: Error?
        var freshWeather: WeatherSnapshot?
        if environment["USE_MOCK_WEATHER"] != "1", let coord = AppConfiguration.shared.homeLocation {
            do {
                let (snapshot, forecast) = try await WeatherService().fetchWeather(for: coord)
                try await CacheService.shared.saveWeather(snapshot, forecast: forecast)
                freshWeather = snapshot
            } catch {
                firstFailure = error
            }
        }

        if environment["USE_MOCK_TASKS"] != "1", AppConfiguration.shared.todoistAPIToken != nil {
            do {
                let tasks = try await TodoistService().fetchTasks()
                try await CacheService.shared.saveTasks(tasks)
            } catch {
                firstFailure = firstFailure ?? error
            }
        }

        // Calendar problems (no permission, offline) must not stop the watch getting weather. A failed fetch is
        // nil, not [], so the watch keeps its agenda instead of showing an empty one as fresh.
        // With mock calendar data there is nothing real to send, so the watch keeps what it has.
        var events: [CalendarEvent]?
        if environment["USE_MOCK_CALENDAR"] != "1" {
            events = try? await CalendarService().fetchUpcomingEvents(hours: 48)
        }
        WatchSync.shared.sendRefresh(events: events, weather: freshWeather)
        // Don't let the task end (and iOS suspend the app) before the snapshot has reached WatchConnectivity.
        await WatchSync.shared.deliverPending()

        try await CacheService.shared.evictStaleEntries()
        if let firstFailure { throw firstFailure }
    }

    fileprivate static func scheduleBGRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.sonas.refresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            SonasLogger.error(SonasLogger.app, "BGAppRefreshTask: scheduling failed", error: error)
        }
    }
}

// MARK: - BackgroundRefreshRun

/// One run of the background refresh: the work, and the `BGTask` that must be told exactly once how it ended.
///
/// The work's own end and the expiration handler can both try to complete the task. Keeping that state on the
/// main actor means they can't race, whichever queue the system calls the expiration handler on.
@MainActor
private final class BackgroundRefreshRun {
    private let task: BGTask
    private var work: Task<Void, Never>?
    private var completed = false

    init(task: BGTask) {
        self.task = task
    }

    /// Sets the expiration handler and starts the refresh. The work task keeps this run alive until it ends.
    func start() {
        // Apple doesn't say which queue calls the expiration handler. A closure written here would inherit the
        // main actor's isolation and trap off the main queue, so it is `@Sendable` (not isolated) and hops over.
        task.expirationHandler = { @Sendable [self] in
            if Thread.isMainThread {
                MainActor.assumeIsolated { self.expire() }
            } else {
                Task { @MainActor in self.expire() }
            }
        }
        work = Task {
            // iOS runs one refresh per request. Without asking for the next one here, the app refreshed
            // once after going to the background and then not again until it was opened.
            SonasApp.scheduleBGRefresh()
            do {
                try await SonasApp.refreshData()
                finish(success: true)
            } catch {
                SonasLogger.error(SonasLogger.app, "BGAppRefreshTask: refresh failed", error: error)
                finish(success: false)
            }
        }
    }

    private func expire() {
        work?.cancel()
        finish(success: false)
    }

    private func finish(success: Bool) {
        guard !completed else { return }
        completed = true
        // Breaks the task -> handler -> run reference cycle; the handler isn't needed once the task is done.
        task.expirationHandler = nil
        task.setTaskCompleted(success: success)
    }
}
