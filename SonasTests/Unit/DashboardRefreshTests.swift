import Foundation
@testable import Sonas
import Testing

// MARK: - DashboardRefreshTests

/// Pull-to-refresh, the toolbar button and ⌘R must reach every panel, not only the two the
/// dashboard view model owns.
@Suite("Dashboard refresh reaches every panel")
@MainActor
struct DashboardRefreshTests {
    private static let cork = HomePlace(latitude: 51.8985, longitude: -8.4756, name: "Cork, Ireland")

    private func makeConfig() -> AppConfiguration {
        let suite = "sonas.tests.\(UUID().uuidString)"
        let config = AppConfiguration(defaults: UserDefaults(suiteName: suite) ?? .standard, homePlaceStore: nil)
        config.setHome(Self.cork)
        return config
    }

    @Test
    func `refreshing everything loads events weather tasks photos and now playing`() async {
        let dashboard = DashboardViewModel(
            locationService: LocationServiceMock(),
            calendarService: CalendarServiceMock(),
            cache: CacheService(container: nil)
        )
        let weather = WeatherViewModel(
            service: WeatherServiceMock(), cache: CacheService(container: nil), config: makeConfig()
        )
        let tasks = TasksViewModel(service: TaskServiceMock(), cache: CacheService(container: nil))
        let photos = PhotoViewModel(service: PhotoServiceMock())
        let nowPlaying = NowPlayingViewModel(service: NowPlayingServiceMock(), jamLinks: InMemoryJamLinkStore())

        await dashboard.refreshEverything(weather: weather, tasks: tasks, photos: photos, nowPlaying: nowPlaying)

        #expect(!dashboard.eventsVM.events.isEmpty)
        #expect(weather.snapshot != nil)
        #expect(!tasks.tasksByProject.isEmpty)
        #expect(!photos.photos.isEmpty)
        #expect(nowPlaying.track == NowPlayingServiceMock.fixture)
    }
}
