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

    func application(
        _: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        FamilyRemoteChanges.handle(userInfo) ? .newData : .noData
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
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.sonas.refresh",
            using: nil
        ) { task in
            SonasLogger.app.info("BGAppRefreshTask: handler invoked")

            var completed = false
            let refreshTask = Task {
                // iOS runs one refresh per request. Without asking for the next one here, the app refreshed
                // once after going to the background and then not again until it was opened.
                await MainActor.run { Self.scheduleBGRefresh() }
                do {
                    try await Self.refreshData()

                    if !completed {
                        completed = true
                        task.setTaskCompleted(success: true)
                    }
                } catch {
                    SonasLogger.error(SonasLogger.app, "BGAppRefreshTask: refresh failed", error: error)
                    if !completed {
                        completed = true
                        task.setTaskCompleted(success: false)
                    }
                }
            }

            task.expirationHandler = {
                refreshTask.cancel()
                if !completed {
                    completed = true
                    task.setTaskCompleted(success: false)
                }
            }
        }
    }

    /// Fetches weather and tasks into the cache, and sends events and weather to the watch.
    ///
    /// Each source is fetched even when another fails: a WeatherKit outage used to skip the tasks, the watch
    /// and the cache clean-up too. The first failure is rethrown at the end so the task reports it.
    private static func refreshData() async throws {
        var firstFailure: Error?
        var freshWeather: WeatherSnapshot?
        if let coord = AppConfiguration.shared.homeLocation {
            do {
                let (snapshot, forecast) = try await WeatherService().fetchWeather(for: coord)
                try await CacheService.shared.saveWeather(snapshot, forecast: forecast)
                freshWeather = snapshot
            } catch {
                firstFailure = error
            }
        }

        if AppConfiguration.shared.todoistAPIToken != nil {
            do {
                let tasks = try await TodoistService().fetchTasks()
                try await CacheService.shared.saveTasks(tasks)
            } catch {
                firstFailure = firstFailure ?? error
            }
        }

        // Calendar problems (no permission, offline) must not stop the watch getting weather. A failed fetch is
        // nil, not [], so the watch keeps its agenda instead of showing an empty one as fresh.
        let events = try? await CalendarService().fetchUpcomingEvents(hours: 48)
        WatchSync.shared.sendRefresh(events: events, weather: freshWeather)

        try await CacheService.shared.evictStaleEntries()
        if let firstFailure { throw firstFailure }
    }

    private static func scheduleBGRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.sonas.refresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            SonasLogger.error(SonasLogger.app, "BGAppRefreshTask: scheduling failed", error: error)
        }
    }
}
