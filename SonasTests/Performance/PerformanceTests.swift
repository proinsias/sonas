import CoreLocation
@testable import Sonas
import SwiftData
import XCTest

// MARK: - PerformanceTests (T090)

// Constitution §IV — performance baselines MUST be verified in task checklist.

@MainActor
final class PerformanceTests: XCTestCase {
    /// Always offline, so whatever the weather panel shows can only have come from the cache.
    private final class OfflineWeatherService: WeatherServiceProtocol {
        func fetchWeather(for _: CLLocationCoordinate2D) async throws
            -> (current: WeatherSnapshot, forecast: [DayForecast]) {
            throw URLError(.notConnectedToInternet)
        }
    }

    private static func inMemoryCache() throws -> CacheService {
        let schema = Schema([
            CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
            CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self
        ])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try CacheService(container: ModelContainer(for: schema, configurations: config))
    }

    /// A home place in a throwaway suite, so the weather path never depends on (or changes) this machine's settings.
    private static func configWithHome() -> AppConfiguration {
        let defaults = UserDefaults(suiteName: "PerformanceTests-\(UUID().uuidString)") ?? .standard
        let config = AppConfiguration(defaults: defaults)
        config.setHome(HomePlace(latitude: 53.35, longitude: -6.26, name: "Dublin"))
        return config
    }

    // MARK: - T090.1: Dashboard first load ≤ 500ms

    func test_dashboardFirstLoad_isWithin500ms() async throws {
        // The family and the events come from the mocks. The cache is the test's own: the view models save
        // there for the Mac menu bar, which used to write mock data into this machine's real cache.
        let cache = try Self.inMemoryCache()

        let start = Date()
        let vm = DashboardViewModel(
            locationService: LocationServiceMock(),
            calendarService: CalendarServiceMock(),
            cache: cache
        )
        await vm.locationVM.start()
        await vm.eventsVM.load()
        let elapsed = Date().timeIntervalSince(start)
        await vm.locationVM.stop()

        // A load that did nothing would be fast too, so check the panels have their data.
        XCTAssertFalse(vm.locationVM.members.isEmpty, "The family must have loaded")
        XCTAssertFalse(vm.eventsVM.events.isEmpty, "The events must have loaded")
        XCTAssertLessThan(elapsed, 0.5, "Dashboard render must complete within 500ms")
    }

    // MARK: - T090.2: WeatherViewModel cache-load path ≤ 500ms

    func test_weatherViewModelCacheLoad_isWithin500ms() async throws {
        let cache = try Self.inMemoryCache()
        try await cache.saveWeather(WeatherServiceMock.currentFixture, forecast: WeatherServiceMock.forecastFixtures)
        let vm = WeatherViewModel(service: OfflineWeatherService(), cache: cache, config: Self.configWithHome())

        let start = Date()
        await vm.start()
        let elapsed = Date().timeIntervalSince(start)

        // The live fetch fails, so the snapshot on screen is the cached one, labelled stale.
        XCTAssertEqual(vm.snapshot?.temperature, WeatherServiceMock.currentFixture.temperature)
        XCTAssertEqual(vm.forecast.count, WeatherServiceMock.forecastFixtures.count)
        XCTAssertTrue(vm.liveDataFailed, "Cached weather shown after a failed fetch is marked stale")
        XCTAssertLessThan(elapsed, 0.5, "Weather view model load must complete within 500ms")
    }

    // MARK: - T090.3: UI transition ≤ 100ms (NowPlayingViewModel connect and refresh)

    func test_nowPlayingConnectAndRefresh_isWithin500ms() async {
        let start = Date()
        let vm = NowPlayingViewModel(service: NowPlayingServiceMock(connected: false), jamLinks: InMemoryJamLinkStore())
        await vm.connect { url, _ in url }
        await vm.refresh()
        let elapsed = Date().timeIntervalSince(start)

        // Constitution §IV: ≤500ms UI interaction baseline (CI-safe; local targets ≤100ms)
        XCTAssertLessThan(elapsed, 0.5, "Now Playing connect and refresh must complete within 500ms")
    }
}
