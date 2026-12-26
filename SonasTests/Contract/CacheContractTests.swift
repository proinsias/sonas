import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - CacheContractTests (T023)

// 🔴 TEST-FIRST GATE — These tests MUST FAIL before CacheService is implemented.
// Uses an in-memory ModelContainer so no disk I/O occurs.

@MainActor
@Suite("Cache Service Contract Tests")
struct CacheContractTests {
    // MARK: - In-memory container factory

    private func makeInMemoryService() throws -> CacheService {
        try CacheService(container: makeInMemoryContainer())
    }

    /// The container itself, for tests that put rows in directly or count what eviction left.
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([
            CachedWeatherSnapshot.self,
            CachedLocationSnapshot.self,
            CachedCalendarEvent.self,
            CachedTask.self,
            CachedJamSession.self
        ])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: config)
    }

    // MARK: - Weather round-trip

    @Test
    func `given weather snapshot when saved then loadWeather_returns_matching_snapshot`() async throws {
        let sut = try makeInMemoryService()
        let snapshot = WeatherSnapshot(
            temperature: 18.5,
            feelsLike: 16.0,
            conditionDescription: "Partly Cloudy",
            conditionSymbolName: "cloud.sun.fill",
            humidity: 0.72,
            windSpeed: 15.0,
            windDirection: 270.0,
            windCompassLabel: "W",
            pressure: 1013.0,
            pressureTrend: .steady,
            airQualityIndex: 42,
            aiqCategory: .good,
            sunriseTime: Date.now,
            sunsetTime: Date.now.addingTimeInterval(43200),
            moonPhase: .firstQuarter,
            fetchedAt: Date.now
        )
        let forecast: [DayForecast] = []

        try await sut.saveWeather(snapshot, forecast: forecast)
        let loaded = await sut.loadWeather()

        #expect(loaded != nil, "Loaded weather must not be nil after save")
        #expect(loaded?.temperature == 18.5, "Temperature must round-trip correctly")
        #expect(loaded?.airQualityIndex == 42, "AQI must round-trip correctly")
        #expect(loaded?.moonPhase == .firstQuarter, "MoonPhase must round-trip correctly")
    }

    // MARK: - evictStaleEntries removes weather older than TTL

    @Test
    func `given weather saved more than a day ago when evictStaleEntries_called then the row is deleted`(
    ) async throws {
        let container = try makeInMemoryContainer()
        let staleSvc = CacheService(container: container)

        let staleDate = Date.now.addingTimeInterval(-25 * 3600) // over a day ago
        let snapshot = WeatherSnapshot(
            temperature: 20.0, feelsLike: 18.0,
            conditionDescription: "Clear", conditionSymbolName: "sun.max.fill",
            humidity: 0.5, windSpeed: 10.0, windDirection: 180.0, windCompassLabel: "S",
            pressure: 1010.0, pressureTrend: .rising, airQualityIndex: nil, aiqCategory: nil,
            sunriseTime: staleDate, sunsetTime: staleDate.addingTimeInterval(43200),
            moonPhase: .fullMoon, fetchedAt: staleDate,
        )
        try await staleSvc.saveWeather(snapshot, forecast: [])
        try await staleSvc.evictStaleEntries()

        // loadWeather alone would pass without eviction: it ignores rows past the same 24-hour TTL itself.
        let rows = try container.mainContext.fetchCount(FetchDescriptor<CachedWeatherSnapshot>())
        #expect(rows == 0, "Weather over a day old must be deleted from the store")
    }

    // MARK: - Location round-trip

    @Test
    func `given family members when saved then loadLocations_returns_matching_members`() async throws {
        let sut = try makeInMemoryService()
        let members = LocationServiceMock.fixtures.filter { $0.location != nil }

        try await sut.saveLocations(members)
        let loaded = await sut.loadLocations()

        #expect(loaded.count == members.count, "All members with locations must be persisted")
    }

    // MARK: - evictStaleEntries removes location snapshots older than 5 minutes

    @Test
    func `given location older than 5 minutes when evictStaleEntries_called then only the stale row is deleted`(
    ) async throws {
        // The TTL contract (5 min) from research.md §Decision 9: rows whose lastUpdated is more than 300 seconds
        // old are deleted. saveLocations stamps rows with now, so the stale one goes into the store directly.
        let container = try makeInMemoryContainer()
        let sut = CacheService(container: container)
        let context = container.mainContext
        for (memberID, age) in [("member-stale", 301.0), ("member-fresh", 60.0)] {
            context.insert(CachedLocationSnapshot(
                memberID: memberID, displayName: memberID, latitude: 53.35, longitude: -6.26,
                placeName: "Home", recordedAt: Date.now.addingTimeInterval(-age),
                lastUpdated: Date.now.addingTimeInterval(-age)
            ))
        }
        try context.save()

        try await sut.evictStaleEntries()

        let left = try context.fetch(FetchDescriptor<CachedLocationSnapshot>()).map(\.memberID)
        #expect(left == ["member-fresh"])
    }
}
