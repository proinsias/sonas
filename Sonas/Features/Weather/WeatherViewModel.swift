import CoreLocation
import Foundation
import Observation

// MARK: - WeatherViewModel (T049)

@Observable
@MainActor
final class WeatherViewModel {
    // MARK: Published state

    private(set) var snapshot: WeatherSnapshot?
    private(set) var forecast: [DayForecast] = []
    private(set) var isLoading: Bool = true
    private(set) var error: PanelError?
    private(set) var lastUpdated: Date?
    private(set) var liveDataFailed: Bool = false

    // MARK: Dependencies

    private let service: any WeatherServiceProtocol
    private let cache: CacheServiceProtocol
    private let config: AppConfiguration
    /// Used when no home place is set: a mock run's stand-in, so the fake weather shows on a fresh simulator.
    private let fallbackHome: CLLocationCoordinate2D?
    private var refreshTimer: Timer?

    /// How long fetched weather counts as current. Older cached weather is shown with its age.
    static let currentFor: TimeInterval = 3600

    /// How often a panel refreshes the weather.
    static let refreshInterval: TimeInterval = 15 * 60

    /// When the last live fetch began, whether or not it worked.
    private var lastFetchAttempt: Date?

    init(
        service: any WeatherServiceProtocol,
        cache: CacheServiceProtocol? = nil,
        config: AppConfiguration = .shared,
        fallbackHome: CLLocationCoordinate2D? = nil,
    ) {
        self.service = service
        self.cache = cache ?? CacheService.shared
        self.config = config
        self.fallbackHome = fallbackHome
    }

    // MARK: - Convenience factory

    static func makeDefault() -> WeatherViewModel {
        let useMock = ProcessInfo.processInfo.environment["USE_MOCK_WEATHER"] == "1"
        // The UI tests run on a fresh simulator with no home place; without a stand-in the mock weather never
        // showed, and a test that needed it passed only if an earlier test had happened to set one.
        return useMock
            ? WeatherViewModel(service: WeatherServiceMock(), fallbackHome: Self.mockHome)
            : WeatherViewModel(service: WeatherService())
    }

    /// Dublin, where the mock weather is set.
    static let mockHome = CLLocationCoordinate2D(latitude: 53.3498, longitude: -6.2603)

    // MARK: - Data loading

    /// Loads the cache, fetches, then refreshes on a timer until `stop()`. For the Apple TV, which shows the
    /// weather for the app's lifetime; panels use `run()`.
    func start() async {
        await showCachedWeather()
        await fetchLive()
        startRefreshTimer()
    }

    /// Keeps the weather current while the calling panel shows it; attach with `.task`, so leaving the panel
    /// ends the loop.
    ///
    /// Each pass fetches only when no fetch has begun within `interval`. Coming back to a panel, or a second
    /// panel showing the weather at the same time, reuses what is on screen instead of fetching again, which
    /// `start()` in `.task` and `stop()` in `onDisappear` did on every appearance.
    func run(every interval: TimeInterval = WeatherViewModel.refreshInterval) async {
        await showCachedWeather()
        while !Task.isCancelled {
            if isDue(every: interval) { await fetchLive() }
            try? await Task.sleep(for: .seconds(interval))
        }
    }

    /// True when no live fetch has begun within `interval`.
    private func isDue(every interval: TimeInterval) -> Bool {
        guard let lastFetchAttempt else { return true }
        return Date.now.timeIntervalSince(lastFetchAttempt) >= interval
    }

    /// Shows the cached weather while nothing newer is on screen, so the first frame has data (SC-002).
    private func showCachedWeather() async {
        guard snapshot == nil else { return }
        if let cached = await cache.loadWeather() {
            snapshot = cached
            forecast = await cache.loadForecast()
            lastUpdated = cached.fetchedAt
            // Weather from hours ago is shown with its age (the stale badge) until a live fetch replaces it,
            // rather than an error, which is what an offline start used to show once the cache was an hour old.
            liveDataFailed = Date.now.timeIntervalSince(cached.fetchedAt) > Self.currentFor
            isLoading = false
        }
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    func refresh() async {
        await fetchLive()
    }

    // MARK: - Private

    private func fetchLive() async {
        lastFetchAttempt = .now
        guard let coordinate = config.homeLocation ?? fallbackHome else {
            isLoading = false
            error = PanelError.notConfigured
            return
        }
        do {
            let (current, days) = try await service.fetchWeather(for: coordinate)
            snapshot = current
            forecast = days
            lastUpdated = current.fetchedAt
            error = nil
            liveDataFailed = false
            isLoading = false
            try? await cache.saveWeather(current, forecast: days)
            SonasLogger.weather.info("WeatherViewModel: live data loaded")
        } catch WeatherServiceError.locationNotConfigured {
            error = .notConfigured
            liveDataFailed = false
            isLoading = false
        } catch {
            if snapshot == nil {
                self.error = PanelError(
                    title: "Weather Unavailable",
                    message: error.localizedDescription,
                    isRetryable: true
                )
                liveDataFailed = false
            } else {
                liveDataFailed = true
            }
            isLoading = false
        }
    }

    private func startRefreshTimer() {
        // start() runs each time the panel appears; replace the timer instead of stacking another.
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.fetchLive() }
        }
    }
}
