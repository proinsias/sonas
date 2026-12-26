import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - MenuBarSummaryTests

/// The Mac menu bar popover: which event is next, how old its data is, and that the Events and Family panels
/// save what it reads.
@MainActor
@Suite("Menu bar popover data")
struct MenuBarSummaryTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func event(_ id: String, startsIn seconds: TimeInterval, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(
            id: id, title: id, startDate: now.addingTimeInterval(seconds),
            endDate: now.addingTimeInterval(seconds + 3600), isAllDay: allDay, calendarName: "Home",
            source: .iCloud, attendees: [], calendarColorHex: nil
        )
    }

    private static func inMemoryCache() throws -> CacheService {
        let schema = Schema([CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
                             CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self])
        return try CacheService(container: ModelContainer(
            for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    // MARK: Next event

    @Test
    func `the next event is the earliest one still to come`() {
        let events = [
            Self.event("late", startsIn: 7200),
            Self.event("soon", startsIn: 600),
            Self.event("mid", startsIn: 3600)
        ]

        #expect(MenuBarSummary.nextEvent(in: events, now: Self.now)?.id == "soon")
    }

    @Test
    func `an event that has started is no longer next, and nothing else is a real answer`() {
        let events = [Self.event("started", startsIn: -60)]

        #expect(MenuBarSummary.nextEvent(in: events, now: Self.now) == nil)
    }

    @Test
    func `the next event moves on once the first one starts`() {
        let events = [Self.event("first", startsIn: 600), Self.event("second", startsIn: 3600)]
        let later = Self.now.addingTimeInterval(900)

        #expect(MenuBarSummary.nextEvent(in: events, now: Self.now)?.id == "first")
        #expect(MenuBarSummary.nextEvent(in: events, now: later)?.id == "second")
    }

    @Test
    func `given an all-day event and a later timed one when the next event is picked then it is the timed one`() {
        let events = [Self.event("birthday", startsIn: 3600, allDay: true), Self.event("meeting", startsIn: 7200)]

        #expect(MenuBarSummary.nextEvent(in: events, now: Self.now)?.id == "meeting")
    }

    @Test
    func `given only an all-day event is coming when the next event is picked then it is shown`() {
        let events = [Self.event("birthday", startsIn: 3600, allDay: true)]

        #expect(MenuBarSummary.nextEvent(in: events, now: Self.now)?.id == "birthday")
    }

    @Test
    func `an event more than a day away is not next`() {
        #expect(MenuBarSummary.nextEvent(in: [Self.event("far", startsIn: 25 * 3600)], now: Self.now) == nil)
    }

    // MARK: Last updated

    @Test
    func `last updated is the most recent save time, not now`() {
        let old = Self.now.addingTimeInterval(-7200)
        let newer = Self.now.addingTimeInterval(-3600)

        #expect(MenuBarSummary.lastUpdated([old, nil, newer]) == newer)
    }

    @Test
    func `last updated is nil when nothing has been saved`() {
        #expect(MenuBarSummary.lastUpdated([nil, nil, nil]) == nil)
    }

    @Test
    func `given a fresh family save when deciding to fetch then the older weather and events decide`() {
        let familySaved = Self.now.addingTimeInterval(-10)
        let eventsSaved = Self.now.addingTimeInterval(-3600)
        let weatherFetched = Self.now.addingTimeInterval(-1800)

        let lastUpdated = MenuBarSummary.lastUpdated([familySaved, eventsSaved, weatherFetched])
        let fetched = MenuBarSummary.oldestFetchedData(eventsSavedAt: eventsSaved, weatherFetchedAt: weatherFetched)

        #expect(lastUpdated == familySaved)
        #expect(fetched == eventsSaved)
        #expect(MenuBarSummary.needsRefresh(lastUpdated: fetched, now: Self.now))
    }

    @Test
    func `given weather was never saved when deciding to fetch then the events time decides`() {
        let eventsSaved = Self.now.addingTimeInterval(-30)

        #expect(MenuBarSummary.oldestFetchedData(eventsSavedAt: eventsSaved, weatherFetchedAt: nil) == eventsSaved)
        #expect(MenuBarSummary.oldestFetchedData(eventsSavedAt: nil, weatherFetchedAt: nil) == nil)
    }

    @Test(arguments: [
        (nil as TimeInterval?, true), (30.0, false), (120.0, false), (121.0, true), (3600.0, true)
    ])
    func `opening the popover fetches only when the data is old or missing`(age: TimeInterval?, expected: Bool) {
        let lastUpdated = age.map { Self.now.addingTimeInterval(-$0) }

        #expect(MenuBarSummary.needsRefresh(lastUpdated: lastUpdated, now: Self.now) == expected)
    }

    // MARK: The panels save what the popover reads

    @Test
    func `loading events saves them for the popover`() async throws {
        let cache = try Self.inMemoryCache()
        let vm = EventsViewModel(service: CalendarServiceMock(), cache: cache)

        await vm.load()

        let saved = await cache.loadEvents()
        #expect(saved.map(\.id).sorted() == CalendarServiceMock.fixtures.map(\.id).sorted())
        #expect(await cache.loadEventsSavedAt() != nil)
    }

    @Test
    func `receiving family locations saves them for the popover`() async throws {
        let cache = try Self.inMemoryCache()
        let vm = LocationViewModel(service: LocationServiceMock(), onArrival: nil, cache: cache)

        await vm.start()
        await vm.stop()

        let saved = await cache.loadLocations()
        #expect(!saved.isEmpty)
        #expect(await cache.loadLocationsSavedAt() != nil)
    }
}
