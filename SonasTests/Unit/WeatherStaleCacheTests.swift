import CoreLocation
import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - WeatherStaleCacheTests

/// Starting offline with weather cached a few hours ago shows that weather, labelled with its age, instead of
/// an error. The cache used to return nothing once its copy was an hour old.
@MainActor
@Suite("Weather stale cache")
struct WeatherStaleCacheTests {
    private final class OfflineWeatherService: WeatherServiceProtocol, @unchecked Sendable {
        func fetchWeather(for _: CLLocationCoordinate2D) async throws
            -> (current: WeatherSnapshot, forecast: [DayForecast]) {
            throw URLError(.notConnectedToInternet)
        }
    }

    private func inMemoryCache() throws -> CacheService {
        let schema = Schema([CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
                             CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self])
        return try CacheService(container: ModelContainer(
            for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    private func configWithHome() -> AppConfiguration {
        let defaults = UserDefaults(suiteName: "WeatherStaleCacheTests-\(UUID().uuidString)") ?? .standard
        let config = AppConfiguration(defaults: defaults)
        config.setHome(HomePlace(latitude: 53.35, longitude: -6.26, name: "Dublin"))
        return config
    }

    /// The mock's current weather, fetched `hoursAgo` hours ago.
    private func snapshot(fetchedHoursAgo hoursAgo: Double) -> WeatherSnapshot {
        let base = WeatherServiceMock.currentFixture
        return WeatherSnapshot(
            temperature: base.temperature, feelsLike: base.feelsLike,
            conditionDescription: base.conditionDescription, conditionSymbolName: base.conditionSymbolName,
            humidity: base.humidity, windSpeed: base.windSpeed, windDirection: base.windDirection,
            windCompassLabel: base.windCompassLabel, pressure: base.pressure, pressureTrend: base.pressureTrend,
            airQualityIndex: base.airQualityIndex, aiqCategory: base.aiqCategory,
            sunriseTime: base.sunriseTime, sunsetTime: base.sunsetTime, moonPhase: base.moonPhase,
            fetchedAt: Date.now.addingTimeInterval(-hoursAgo * 3600)
        )
    }

    @Test
    func `given weather cached three hours ago when starting offline then it is shown with its age`() async throws {
        let cache = try inMemoryCache()
        try await cache.saveWeather(snapshot(fetchedHoursAgo: 3), forecast: [])
        let vm = WeatherViewModel(service: OfflineWeatherService(), cache: cache, config: configWithHome())

        await vm.start()
        vm.stop()

        #expect(vm.snapshot != nil, "The cached weather stays on screen")
        #expect(vm.error == nil, "No error card while there is weather to show")
        #expect(vm.liveDataFailed, "The stale badge shows its age")
    }

    @Test
    func `given weather cached two days ago then it is too old to show`() async throws {
        let cache = try inMemoryCache()
        try await cache.saveWeather(snapshot(fetchedHoursAgo: 48), forecast: [])

        #expect(await cache.loadWeather() == nil)
    }
}
