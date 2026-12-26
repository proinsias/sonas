import CoreLocation
import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - PanelRestartTests

/// Each panel calls its view model's `start()` every time it appears (rotation, section switches).
/// The view models live as long as `SonasRootView`, so a restart must replace the previous
/// refresh timer or location stream, not add another one that `stop()` can no longer reach.
///
/// `WeatherViewModel.start()` replaces its timer the same way, but no test here covers that: its refresh
/// interval is a fixed 15 minutes, too long for a test to watch a leaked timer fire. The weather test below
/// covers a different case, two overlapping `run()` loops fetching once.
@MainActor
@Suite("Panel restart")
struct PanelRestartTests {
    /// Short enough that a leaked timer fires several times while the test waits.
    private static let fastRefresh: TimeInterval = 0.05
    private static let waitAfterStop: Duration = .milliseconds(300)

    // MARK: Fakes

    private final class CountingTaskService: TaskServiceProtocol, @unchecked Sendable {
        /// Connected, or `fetchLive()` returns before reaching the service.
        let isConnected = true
        private(set) var fetchCount = 0

        func fetchTasks() async throws -> [TodoTask] {
            fetchCount += 1
            return []
        }

        func fetchProjects() async throws -> [TaskProject] {
            []
        }

        func completeTask(id _: String) async throws {}
        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}
    }

    /// Hands out a fresh stream per subscription, each yielding one value at once (so `start()`
    /// returns), and counts how many of those streams have been torn down.
    private final class StreamCountingLocationService: LocationServiceProtocol, @unchecked Sendable {
        private(set) var terminatedStreams = 0
        let unavailableReason: LocationServiceError? = nil

        var familyLocations: AsyncStream<[FamilyMember]> {
            AsyncStream { continuation in
                continuation.onTermination = { [weak self] _ in
                    Task { @MainActor in self?.terminatedStreams += 1 }
                }
                continuation.yield([])
            }
        }

        func startPublishing() async {}
        func stopPublishing() async {}
        func refresh() async throws -> [FamilyMember] {
            []
        }
    }

    private static func inMemoryCache() throws -> CacheService {
        let schema = Schema([CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
                             CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self])
        return try CacheService(container: ModelContainer(
            for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    /// Counts how often the service is started and stopped. Each start opens a stream that yields at once.
    private final class StartStopCountingLocationService: LocationServiceProtocol, @unchecked Sendable {
        private(set) var starts = 0
        private(set) var stops = 0
        private(set) var familyLocations = AsyncStream<[FamilyMember]> { $0.finish() }
        private var continuation: AsyncStream<[FamilyMember]>.Continuation?

        func startPublishing() async {
            starts += 1
            let (stream, continuation) = AsyncStream.makeStream(of: [FamilyMember].self)
            familyLocations = stream
            self.continuation = continuation
            continuation.yield([])
        }

        func stopPublishing() async {
            stops += 1
            continuation?.finish()
        }

        func refresh() async throws -> [FamilyMember] {
            []
        }
    }

    // MARK: Tests

    @Test
    func `given tasks started twice when stopped then no refresh timer keeps firing`() async throws {
        let service = CountingTaskService()
        let vm = try TasksViewModel(service: service, cache: Self.inMemoryCache(), refreshInterval: Self.fastRefresh)

        await vm.start()
        await vm.start()
        vm.stop()
        let fetchesAtStop = service.fetchCount
        try await Task.sleep(for: Self.waitAfterStop)

        #expect(service.fetchCount == fetchesAtStop)
    }

    @Test
    func `given location started twice then the first stream is torn down`() async throws {
        let service = StreamCountingLocationService()
        let vm = LocationViewModel(service: service, cache: CacheService(container: nil))

        await vm.start()
        await vm.start()
        try await Task.sleep(for: .milliseconds(100))

        #expect(service.terminatedStreams == 1)
        await vm.stop()
    }

    @Test
    func `given the card and the detail screen overlap when the card goes away then the family stays live`(
    ) async throws {
        let service = StartStopCountingLocationService()
        let vm = LocationViewModel(service: service, onArrival: nil, cache: CacheService(container: nil))

        let card = Task { await vm.run() }
        try await Task.sleep(for: .milliseconds(100))
        let detail = Task { await vm.run() }
        try await Task.sleep(for: .milliseconds(100))
        card.cancel()
        await card.value

        #expect(service.starts == 1, "The screen reuses the card's stream")
        #expect(service.stops == 0, "The screen is still showing the family")

        detail.cancel()
        await detail.value
        #expect(service.stops == 1, "The last panel to leave stops the service")
    }

    // MARK: run()

    private final class CountingWeatherService: WeatherServiceProtocol, @unchecked Sendable {
        private(set) var fetchCount = 0

        func fetchWeather(for _: CLLocationCoordinate2D) async throws
            -> (current: WeatherSnapshot, forecast: [DayForecast]) {
            fetchCount += 1
            return (WeatherServiceMock.currentFixture, WeatherServiceMock.forecastFixtures)
        }
    }

    @Test
    func `given two weather panels overlap when both run then the weather is fetched once`() async throws {
        let service = CountingWeatherService()
        let defaults = UserDefaults(suiteName: "PanelRestartTests-\(UUID().uuidString)") ?? .standard
        let config = AppConfiguration(defaults: defaults)
        config.setHome(HomePlace(latitude: 53.35, longitude: -6.26, name: "Dublin"))
        let vm = try WeatherViewModel(service: service, cache: Self.inMemoryCache(), config: config)

        let card = Task { await vm.run() }
        try await Task.sleep(for: .milliseconds(200))
        let screen = Task { await vm.run() }
        try await Task.sleep(for: .milliseconds(200))
        card.cancel()
        screen.cancel()
        await card.value
        await screen.value

        #expect(service.fetchCount == 1, "The second panel reuses the weather the first one fetched")
    }

    @Test
    func `given the tasks panel comes back within the refresh interval then it does not fetch again`() async throws {
        let service = CountingTaskService()
        let vm = try TasksViewModel(service: service, cache: Self.inMemoryCache(), refreshInterval: 60)

        let first = Task { await vm.run() }
        try await Task.sleep(for: .milliseconds(200))
        first.cancel()
        await first.value
        let again = Task { await vm.run() }
        try await Task.sleep(for: .milliseconds(200))
        again.cancel()
        await again.value

        #expect(service.fetchCount == 1)
    }

    @Test
    func `given the refresh interval passes when the tasks panel runs then it fetches again`() async throws {
        let service = CountingTaskService()
        let vm = try TasksViewModel(service: service, cache: Self.inMemoryCache(), refreshInterval: Self.fastRefresh)

        let loop = Task { await vm.run() }
        try await Task.sleep(for: .milliseconds(400))
        loop.cancel()
        await loop.value

        #expect(service.fetchCount >= 3, "One fetch per interval while the panel shows")
    }
}
