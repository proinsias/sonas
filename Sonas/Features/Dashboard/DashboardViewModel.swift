import Foundation
import Observation

// MARK: - DashboardViewModel (T040)

@Observable
@MainActor
final class DashboardViewModel {
    // MARK: Sub-ViewModels (injected for testability)

    let locationVM: LocationViewModel
    let eventsVM: EventsViewModel

    // MARK: State

    private(set) var isShowingSettings: Bool = false

    /// - Parameter cache: Where the family and events are saved for the Mac menu bar; nil means
    ///   `CacheService.shared`. Tests pass their own so they never write into the app's cache.
    init(
        locationService: any LocationServiceProtocol,
        calendarService: any CalendarServiceProtocol,
        cache: CacheServiceProtocol? = nil,
    ) {
        locationVM = LocationViewModel(service: locationService, cache: cache)
        eventsVM = EventsViewModel(service: calendarService, cache: cache)
    }

    // MARK: - Convenience factory

    static func makeDefault() -> DashboardViewModel {
        let useMockLocation = ProcessInfo.processInfo.environment["USE_MOCK_LOCATION"] == "1"
        let useMockCalendar = ProcessInfo.processInfo.environment["USE_MOCK_CALENDAR"] == "1"

        return DashboardViewModel(
            locationService: useMockLocation ? LocationServiceMock() : LocationService(),
            calendarService: useMockCalendar ? CalendarServiceMock() : CalendarService(),
        )
    }

    // MARK: - Settings

    func showSettings() {
        isShowingSettings = true
    }

    func hideSettings() {
        isShowingSettings = false
    }

    // MARK: - Dashboard-level refresh

    func refreshAll() async {
        async let locationRefresh: () = locationVM.refresh()
        async let calendarRefresh: () = eventsVM.refresh()
        _ = await (locationRefresh, calendarRefresh)
    }

    /// Refreshes every panel at once. Pull-to-refresh, the toolbar button and ⌘R all call this;
    /// `SonasRootView` owns the other view models, so it passes them in.
    /// - Parameter nowPlaying: Optional only so a caller that has not passed it yet still builds; without it the
    ///   Now Playing card keeps its old track until its own 30-second poll.
    func refreshEverything(
        weather: WeatherViewModel,
        tasks: TasksViewModel,
        photos: PhotoViewModel,
        nowPlaying: NowPlayingViewModel? = nil
    ) async {
        async let dashboard: () = refreshAll()
        async let weatherRefresh: () = weather.refresh()
        async let tasksRefresh: () = tasks.refresh()
        async let photosRefresh: () = photos.reload()
        async let nowPlayingRefresh: Void? = nowPlaying?.refresh()
        _ = await (dashboard, weatherRefresh, tasksRefresh, photosRefresh, nowPlayingRefresh)
    }
}
