import Foundation
import Network
import Observation

@Observable
final class MenuBarState: @unchecked Sendable {
    private(set) var familyLocations: [FamilyMember] = []
    private(set) var nextEvent: CalendarEvent?
    private(set) var weatherSummary: WeatherSnapshot?
    private(set) var lastUpdated: Date?
    /// When the oldest of the cached events and weather was saved: what decides whether opening the popover
    /// fetches them again (`MenuBarSummary.oldestFetchedData`).
    private(set) var fetchedDataSavedAt: Date?
    var isOffline: Bool = false

    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "MenuBarStateMonitor")

    /// Reads the cache. `lastUpdated` is when the cached data was saved, not when it was read, and `nextEvent`
    /// is worked out afresh each time, so an event that has started drops off.
    @MainActor
    func refresh() async {
        let cache = CacheService.shared
        async let locations = cache.loadLocations()
        async let events = cache.loadEvents()
        async let weather = cache.loadWeather()
        async let locationsSavedAt = cache.loadLocationsSavedAt()
        async let eventsSavedAt = cache.loadEventsSavedAt()

        let (fetchedLocations, fetchedEvents, fetchedWeather) = await (locations, events, weather)
        let (locationsTime, eventsTime) = await (locationsSavedAt, eventsSavedAt)
        let savedAt = [locationsTime, eventsTime, fetchedWeather?.fetchedAt]

        // Only update if we have data, or keep old cached data if offline
        if !fetchedLocations.isEmpty { familyLocations = fetchedLocations }
        if fetchedWeather != nil { weatherSummary = fetchedWeather }
        nextEvent = MenuBarSummary.nextEvent(in: fetchedEvents, now: .now)
        lastUpdated = MenuBarSummary.lastUpdated(savedAt)
        fetchedDataSavedAt = MenuBarSummary.oldestFetchedData(
            eventsSavedAt: eventsTime, weatherFetchedAt: fetchedWeather?.fetchedAt
        )
    }

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isOffline = (path.status != .satisfied)
            }
        }
        monitor.start(queue: monitorQueue)
    }

    deinit {
        monitor.cancel()
    }
}
