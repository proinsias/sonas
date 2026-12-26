import CoreLocation
import Foundation
@testable import Sonas
import Testing

/// How a watch snapshot ages its weather, carries over what the phone hasn't loaded yet and refreshes in
/// the background. Split from WatchSnapshotTests to keep each suite within SwiftLint's length limits.
@Suite("WatchSnapshot refresh and carry-over")
struct WatchSnapshotRefreshTests {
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
}
