import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - CacheServiceTests (T085)

@MainActor
@Suite("Cache Service Unit Tests")
struct CacheServiceTests {
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([
            CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
            CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self
        ])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: config)
    }

    // MARK: - T085.1: loadWeather returns nil after TTL eviction

    @Test
    func `given weather saved more than a day ago when evictStaleEntries_called then the row is deleted`(
    ) async throws {
        let container = try makeInMemoryContainer()
        let sut = CacheService(container: container)
        let staleSnapshot = WeatherSnapshot(
            temperature: 15.0, feelsLike: 13.0, conditionDescription: "Clear", conditionSymbolName: "sun.max.fill",
            humidity: 0.5, windSpeed: 10.0, windDirection: 180.0, windCompassLabel: "S",
            pressure: 1010.0, pressureTrend: .steady, airQualityIndex: nil, aiqCategory: nil,
            sunriseTime: Date(timeIntervalSinceNow: -43200), sunsetTime: Date(timeIntervalSinceNow: 0),
            moonPhase: .newMoon, fetchedAt: Date(timeIntervalSinceNow: -25 * 3600), // over a day ago
        )
        try await sut.saveWeather(staleSnapshot, forecast: [])
        try await sut.evictStaleEntries()
        // Counted in the store: loadWeather returns nil past the TTL whether or not eviction ran.
        let rows = try container.mainContext.fetchCount(FetchDescriptor<CachedWeatherSnapshot>())
        #expect(rows == 0, "Weather over a day old must be deleted from the store")
    }

    @Test
    func `given weather saved an hour ago when evictStaleEntries_called then the row is kept`() async throws {
        let container = try makeInMemoryContainer()
        let sut = CacheService(container: container)
        let snapshot = WeatherSnapshot(
            temperature: 15.0, feelsLike: 13.0, conditionDescription: "Clear", conditionSymbolName: "sun.max.fill",
            humidity: 0.5, windSpeed: 10.0, windDirection: 180.0, windCompassLabel: "S",
            pressure: 1010.0, pressureTrend: .steady, airQualityIndex: nil, aiqCategory: nil,
            sunriseTime: Date(timeIntervalSinceNow: -43200), sunsetTime: Date(timeIntervalSinceNow: 0),
            moonPhase: .newMoon, fetchedAt: Date(timeIntervalSinceNow: -3600),
        )
        try await sut.saveWeather(snapshot, forecast: [])
        try await sut.evictStaleEntries()
        let rows = try container.mainContext.fetchCount(FetchDescriptor<CachedWeatherSnapshot>())
        #expect(rows == 1, "Weather within the 24-hour TTL stays for the offline first frame")
    }

    // MARK: - T085.2: Location staleness thresholds

    @Test
    func `given fresh location snapshot then isStale is false`() {
        let snapshot = LocationSnapshot(
            coordinate: .init(latitude: 53.3, longitude: -6.2),
            placeName: "Dublin",
            recordedAt: Date.now.addingTimeInterval(-60), // 1 minute ago
        )
        #expect(!snapshot.isStale, "Snapshot recorded 1 minute ago must not be stale")
        #expect(snapshot.staleness == .fresh, "Must be .fresh")
    }

    @Test
    func `given location snapshot 10 minutes old then staleness is stale`() {
        let snapshot = LocationSnapshot(
            coordinate: .init(latitude: 53.3, longitude: -6.2),
            placeName: "Dublin",
            recordedAt: Date.now.addingTimeInterval(-600), // 10 minutes ago
        )
        #expect(snapshot.isStale, "Snapshot recorded 10 minutes ago must be stale")
        #expect(snapshot.staleness == .stale, "Must be .stale (between 5 and 30 min)")
    }

    @Test
    func `given location snapshot 35 minutes old then staleness is veryStale`() {
        let snapshot = LocationSnapshot(
            coordinate: .init(latitude: 53.3, longitude: -6.2),
            placeName: "Dublin",
            recordedAt: Date.now.addingTimeInterval(-2100), // 35 minutes ago
        )
        #expect(snapshot.staleness == .veryStale, "Must be .veryStale (>30 min)")
        #expect(snapshot.ageLabel == "Location unavailable", "Very stale ageLabel must be 'Location unavailable'")
    }
}
