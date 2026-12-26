import CoreLocation
import Foundation
@testable import Sonas
import Testing

@Suite("WatchSnapshot")
struct WatchSnapshotTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func member(_ name: String, age: TimeInterval?) -> FamilyMember {
        FamilyMember(
            id: name,
            displayName: name,
            location: age.map {
                LocationSnapshot(
                    coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                    placeName: "Home",
                    recordedAt: Date.now.addingTimeInterval(-$0)
                )
            }
        )
    }

    private func event(
        _ title: String, start: TimeInterval, length: TimeInterval = 3600, allDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: title, title: title,
            startDate: now.addingTimeInterval(start), endDate: now.addingTimeInterval(start + length),
            isAllDay: allDay, calendarName: "Family", source: .iCloud, attendees: [], calendarColorHex: nil
        )
    }

    private func weather(_ celsius: Double, fetchedAt: Date? = nil) -> WeatherSnapshot {
        WeatherSnapshot(
            temperature: celsius, feelsLike: celsius, conditionDescription: "Clear",
            conditionSymbolName: "sun.max.fill", humidity: 0.5, windSpeed: 10, windDirection: 180,
            windCompassLabel: "S", pressure: 1010, pressureTrend: .steady, airQualityIndex: nil,
            aiqCategory: nil, sunriseTime: now, sunsetTime: now, moonPhase: .newMoon, fetchedAt: fetchedAt ?? now
        )
    }

    @Test
    func `limits members to four`() {
        let many = (1 ... 7).map { member("P\($0)", age: 10) }
        let snap = WatchSnapshot.make(members: many, events: [], weather: nil, useFahrenheit: false, now: now)
        #expect(snap.members.count == WatchSnapshot.maxMembers)
    }

    @Test
    func `next event skips finished events and picks the soonest`() {
        let events = [
            event("Later", start: 7200),
            event("Over", start: -7200, length: 3600),
            event("Soon", start: 600)
        ]
        let snap = WatchSnapshot.make(members: [], events: events, weather: nil, useFahrenheit: false, now: now)
        #expect(snap.nextEvent?.title == "Soon")
    }

    @Test
    func `no upcoming events yields nil`() {
        let snap = WatchSnapshot.make(
            members: [], events: [event("Over", start: -7200)], weather: nil, useFahrenheit: true, now: now
        )
        #expect(snap.nextEvent == nil)
        #expect(snap.useFahrenheit)
    }

    @Test
    func `next event carries its end time for complications`() {
        let snap = WatchSnapshot.make(
            members: [], events: [event("Soon", start: 600, length: 1800)], weather: nil, useFahrenheit: false, now: now
        )
        #expect(snap.nextEvent?.end == now.addingTimeInterval(2400))
    }

    @Test
    func `carries several upcoming events soonest first and caps them`() {
        let events = (1 ... 12).map { event("E\($0)", start: TimeInterval($0) * 600) }.reversed()
        let snap = WatchSnapshot.make(members: [], events: Array(events), weather: nil, useFahrenheit: false, now: now)
        #expect(snap.events.count == WatchSnapshot.maxEvents)
        #expect(snap.events.map(\.title).first == "E1")
        #expect(snap.events == snap.events.sorted { $0.start < $1.start })
    }

    @Test
    func `upcoming event advances when the first one ends`() {
        let snap = WatchSnapshot.make(
            members: [],
            events: [event("First", start: 60, length: 600), event("Second", start: 1800, length: 600)],
            weather: nil, useFahrenheit: false, now: now
        )
        #expect(snap.upcomingEvent(at: now)?.title == "First")
        #expect(snap.upcomingEvent(at: now.addingTimeInterval(700))?.title == "Second")
        #expect(snap.upcomingEvent(at: now.addingTimeInterval(3000)) == nil)
    }

    @Test
    func `given an all-day event and a timed one when asked for the next event then the timed one is next`() {
        let snap = WatchSnapshot.make(
            members: [],
            events: [event("Birthday", start: -3600, length: 24 * 3600, allDay: true), event("Meeting", start: 7200)],
            weather: nil, useFahrenheit: false, now: now
        )
        #expect(snap.upcomingEvent(at: now)?.title == "Meeting")
    }

    @Test
    func `given only an all-day event is left when asked for the next event then the all-day one is shown`() {
        let snap = WatchSnapshot.make(
            members: [],
            events: [event("Birthday", start: -3600, length: 24 * 3600, allDay: true), event("Meeting", start: 600)],
            weather: nil, useFahrenheit: false, now: now
        )
        #expect(snap.upcomingEvent(at: now.addingTimeInterval(7200))?.title == "Birthday")
    }

    @Test
    func `decodes a legacy snapshot that stored a single nextEvent`() throws {
        let json = """
        {"members":[],"nextEvent":{"title":"Old","start":100,"end":200,"isAllDay":false},
         "useFahrenheit":false,"updatedAt":50}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        let snap = try decoder.decode(WatchSnapshot.self, from: Data(json.utf8))
        #expect(snap.events.map(\.title) == ["Old"])
    }

    @Test
    func `a snapshot with only events has content`() {
        let snap = WatchSnapshot.make(
            members: [], events: [event("Soon", start: 600)], weather: nil, useFahrenheit: false, now: now
        )
        #expect(snap.hasContent)
        #expect(snap.members.isEmpty)
        #expect(snap.weather == nil)
    }

    @Test
    func `a snapshot with only weather has content`() {
        let snap = WatchSnapshot(
            members: [], events: [],
            weather: .init(temperatureCelsius: 20, symbolName: "sun.max.fill", conditionDescription: "Clear"),
            useFahrenheit: false, updatedAt: now
        )
        #expect(snap.hasContent)
    }

    @Test
    func `an empty snapshot has no content`() {
        let snap = WatchSnapshot.make(members: [], events: [], weather: nil, useFahrenheit: false, now: now)
        #expect(!snap.hasContent)
    }

    @Test
    func `events that all ended leave no content`() {
        let snap = WatchSnapshot.make(
            members: [], events: [event("Over", start: -7200)], weather: nil, useFahrenheit: false, now: now
        )
        #expect(!snap.hasContent)
    }

    @Test
    func `freshness is quiet until fifteen minutes and old after an hour`() {
        let snap = WatchSnapshot(members: [], events: [], weather: nil, useFahrenheit: false, updatedAt: now)
        #expect(snap.freshness(at: now.addingTimeInterval(900)) == .current)
        #expect(snap.freshness(at: now.addingTimeInterval(901)) == .aging)
        #expect(snap.freshness(at: now.addingTimeInterval(3599)) == .aging)
        #expect(snap.freshness(at: now.addingTimeInterval(3600)) == .old)
    }

    @Test
    func `given no new weather when a background refresh runs then the family and the old weather keep their age`() {
        let previous = WatchSnapshot.make(
            members: [member("Alice", age: 10)], events: [],
            weather: weather(18), useFahrenheit: false, now: now
        )
        let later = now.addingTimeInterval(3 * 3600)
        let next = previous.refreshed(
            events: [event("Soon", start: 4 * 3600)], weather: nil, useFahrenheit: true, now: later
        )
        #expect(next.members == previous.members)
        #expect(next.weather == previous.weather)
        #expect(next.events.map(\.title) == ["Soon"])
        #expect(next.useFahrenheit)
        // The calendar is new, but the weather is still the reading fetched three hours ago.
        #expect(next.updatedAt == later)
        #expect(next.weatherUpdatedAt == now)
        #expect(next.oldestUpdate == now)
        #expect(next.freshness(at: later) == .old)
    }

    @Test
    func `given a cached reading when a snapshot is built then the weather keeps its own fetch time`() {
        let fetched = now.addingTimeInterval(-5 * 3600)
        let snap = WatchSnapshot.make(
            members: [], events: [], weather: weather(12, fetchedAt: fetched), useFahrenheit: false, now: now
        )
        #expect(snap.updatedAt == now)
        #expect(snap.weather?.fetchedAt == fetched)
        #expect(snap.weatherUpdatedAt == fetched)
    }

    @Test
    func `given new weather and a failed calendar fetch when refreshed then the weather counts as fresh`() {
        let previous = WatchSnapshot.make(
            members: [], events: [event("Soon", start: 3 * 3600)], weather: weather(18), useFahrenheit: false,
            now: now
        )
        let later = now.addingTimeInterval(3 * 3600 - 60)
        let next = previous.refreshed(
            events: nil, weather: weather(21, fetchedAt: later), useFahrenheit: false, now: later
        )
        #expect(next.updatedAt == now)
        #expect(next.weatherUpdatedAt == later)
    }

    @Test
    func `given a snapshot from an older version when decoded then its weather has no time of its own`() throws {
        let json = """
        {"members":[],"events":[],"useFahrenheit":false,"updatedAt":50,
         "weather":{"temperatureCelsius":20,"symbolName":"sun.max.fill","conditionDescription":"Clear"}}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        let snap = try decoder.decode(WatchSnapshot.self, from: Data(json.utf8))
        #expect(snap.weather?.temperatureCelsius == 20)
        #expect(snap.weather?.fetchedAt == nil)
        #expect(snap.weatherUpdatedAt == Date(timeIntervalSinceReferenceDate: 50))
    }

    @Test
    func `given an older reading with no time when carried over then it is as old as its snapshot`() {
        let legacy = WatchSnapshot(
            members: [], events: [],
            weather: .init(temperatureCelsius: 20, symbolName: "sun.max.fill", conditionDescription: "Clear"),
            useFahrenheit: false, updatedAt: now
        )
        let later = now.addingTimeInterval(3600)
        let next = legacy.refreshed(events: [], weather: nil, useFahrenheit: false, now: later)
        #expect(next.weather?.fetchedAt == now)
        #expect(next.weatherUpdatedAt == now)
    }

    // MARK: Carrying over what the phone doesn't know yet

    @Test
    func `given the family and events are not loaded when carried over then the watch keeps the previous ones`() {
        let previous = WatchSnapshot.make(
            members: [member("Alice", age: 10)], events: [event("Soon", start: 3600)],
            weather: nil, useFahrenheit: false, now: now
        )
        let later = now.addingTimeInterval(600)
        let weatherOnly = WatchSnapshot.make(
            members: [], events: [], weather: weather(19, fetchedAt: later), useFahrenheit: false, now: later
        )
        let next = weatherOnly.carryingOver(from: previous, membersKnown: false, eventsKnown: false, now: later)
        #expect(next.members == previous.members)
        #expect(next.events.map(\.title) == ["Soon"])
        // The kept agenda is as old as before; only the weather is new.
        #expect(next.updatedAt == now)
        #expect(next.weather?.temperatureCelsius == 19)
    }

    @Test
    func `given loaded but empty lists when carried over then the empty lists are sent`() {
        let previous = WatchSnapshot.make(
            members: [member("Alice", age: 10)], events: [event("Soon", start: 3600)],
            weather: weather(18), useFahrenheit: false, now: now
        )
        let later = now.addingTimeInterval(600)
        let built = WatchSnapshot.make(members: [], events: [], weather: nil, useFahrenheit: false, now: later)
        let next = built.carryingOver(from: previous, membersKnown: true, eventsKnown: true, now: later)
        #expect(next.members.isEmpty)
        #expect(next.events.isEmpty)
        #expect(next.updatedAt == later)
        #expect(next.weather == previous.weather)
    }

    @Test
    func `given nothing was sent before when carried over then the snapshot is unchanged`() {
        let built = WatchSnapshot.make(
            members: [], events: [], weather: weather(18), useFahrenheit: false, now: now
        )
        #expect(built.carryingOver(from: nil, membersKnown: false, eventsKnown: false, now: now) == built)
    }

    @Test
    func `a failed calendar fetch keeps the upcoming events and the old update time`() {
        let previous = WatchSnapshot.make(
            members: [], events: [event("Ended", start: -1200, length: 1800), event("Soon", start: 3600)],
            weather: nil, useFahrenheit: false, now: now
        )
        let later = now.addingTimeInterval(1800)
        let next = previous.refreshed(events: nil, weather: weather(20), useFahrenheit: false, now: later)
        #expect(next.events.map(\.title) == ["Soon"])
        #expect(next.weather?.temperatureCelsius == 20)
        #expect(next.updatedAt == now)
    }

    @Test
    func `a background refresh replaces the weather when there is a new reading`() {
        let previous = WatchSnapshot.make(
            members: [], events: [], weather: weather(18), useFahrenheit: false, now: now
        )
        let next = previous.refreshed(
            events: [], weather: weather(25), useFahrenheit: false, now: now
        )
        #expect(next.weather?.temperatureCelsius == 25)
    }

    @Test
    func `round trips through JSON`() throws {
        let snap = WatchSnapshot.make(
            members: [member("Alice", age: 10)], events: [event("Soon", start: 60)],
            weather: nil, useFahrenheit: false, now: now
        )
        #expect(try WatchSnapshot.decode(snap.encoded()) == snap)
    }

    @Test
    func `staleness is computed at display time`() {
        let member = WatchSnapshot.Member(id: "a", name: "A", placeName: "Home", recordedAt: now)
        #expect(!member.isStale(now: now.addingTimeInterval(299)))
        #expect(member.isStale(now: now.addingTimeInterval(300)))
        #expect(WatchSnapshot.Member(id: "b", name: "B", placeName: nil, recordedAt: nil).isStale(now: now))
    }
}

@Suite("WatchSnapshotStorage")
struct WatchSnapshotStorageTests {
    private func makeDefaults() -> UserDefaults {
        let name = "WatchSnapshotStorageTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private let snapshot = WatchSnapshot(
        members: [.init(id: "1", name: "Alice", placeName: "Home", recordedAt: Date(timeIntervalSince1970: 1))],
        nextEvent: .init(
            title: "Soccer",
            start: Date(timeIntervalSince1970: 100),
            end: Date(timeIntervalSince1970: 200),
            isAllDay: false
        ),
        weather: .init(temperatureCelsius: 20, symbolName: "sun.max.fill", conditionDescription: "Clear"),
        useFahrenheit: true,
        updatedAt: Date(timeIntervalSince1970: 50)
    )

    @Test
    func `saved snapshot loads back identically`() throws {
        let defaults = makeDefaults()
        try WatchSnapshotStorage.save(snapshot.encoded(), to: defaults)
        #expect(WatchSnapshotStorage.load(from: defaults) == snapshot)
    }

    @Test
    func `missing or corrupt data loads as nil`() {
        let defaults = makeDefaults()
        #expect(WatchSnapshotStorage.load(from: defaults) == nil)
        WatchSnapshotStorage.save(Data("not json".utf8), to: defaults)
        #expect(WatchSnapshotStorage.load(from: defaults) == nil)
    }
}

@Suite("ComplicationTimeline")
struct ComplicationTimelineTests {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func snapshot(events: [WatchSnapshot.Event], updated: Date? = nil) -> WatchSnapshot {
        WatchSnapshot(members: [], events: events, weather: nil, useFahrenheit: false, updatedAt: updated ?? now)
    }

    @Test
    func `starts now, is sorted, unique and capped`() {
        let dates = ComplicationTimeline.dates(for: snapshot(events: []), now: now)
        #expect(dates.first == now)
        #expect(dates == dates.sorted())
        #expect(Set(dates).count == dates.count)
        #expect(dates.count <= ComplicationTimeline.maxEntries)
    }

    @Test
    func `schedules an entry exactly when each event ends`() {
        let end1 = now.addingTimeInterval(1234)
        let end2 = now.addingTimeInterval(5000)
        let events = [
            WatchSnapshot.Event(title: "A", start: now, end: end1, isAllDay: false),
            WatchSnapshot.Event(title: "B", start: end1, end: end2, isAllDay: false)
        ]
        let dates = ComplicationTimeline.dates(for: snapshot(events: events), now: now)
        #expect(dates.contains(end1))
        #expect(dates.contains(end2))
    }

    @Test
    func `ignores events that already ended or end beyond the horizon`() {
        let past = now.addingTimeInterval(-60)
        let far = now.addingTimeInterval(ComplicationTimeline.horizon + 3600)
        let events = [
            WatchSnapshot.Event(title: "Done", start: past.addingTimeInterval(-60), end: past, isAllDay: false),
            WatchSnapshot.Event(title: "Far", start: now, end: far, isAllDay: false)
        ]
        let dates = ComplicationTimeline.dates(for: snapshot(events: events), now: now)
        #expect(!dates.contains(past))
        #expect(!dates.contains(far))
    }

    @Test
    func `schedules the moment weather data goes stale`() {
        let dates = ComplicationTimeline.dates(for: snapshot(events: []), now: now)
        #expect(dates.contains(now.addingTimeInterval(ComplicationTimeline.weatherStaleAfter + 1)))
    }

    @Test
    func `given an older weather reading when the timeline is planned then weather goes stale from its own time`() {
        let fetched = now.addingTimeInterval(-3600)
        let snap = WatchSnapshot(
            members: [], events: [],
            weather: .init(
                temperatureCelsius: 20, symbolName: "sun.max.fill", conditionDescription: "Clear", fetchedAt: fetched
            ),
            useFahrenheit: false, updatedAt: now
        )
        let dates = ComplicationTimeline.dates(for: snap, now: now)
        #expect(dates.contains(fetched.addingTimeInterval(ComplicationTimeline.weatherStaleAfter + 1)))
        #expect(!dates.contains(now.addingTimeInterval(ComplicationTimeline.weatherStaleAfter + 1)))
    }
}
