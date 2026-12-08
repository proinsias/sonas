@testable import Sonas
import CoreLocation
import Foundation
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

    private func event(_ title: String, start: TimeInterval, length: TimeInterval = 3600) -> CalendarEvent {
        CalendarEvent(
            id: title, title: title,
            startDate: now.addingTimeInterval(start), endDate: now.addingTimeInterval(start + length),
            isAllDay: false, calendarName: "Family", source: .iCloud, attendees: [], calendarColorHex: nil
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
    func `round trips through JSON`() throws {
        let snap = WatchSnapshot.make(
            members: [member("Alice", age: 10)], events: [event("Soon", start: 60)],
            weather: nil, useFahrenheit: false, now: now
        )
        #expect(try WatchSnapshot.decode(snap.encoded()) == snap)
    }

    @Test
    func `staleness is computed at display time`() {
        let m = WatchSnapshot.Member(id: "a", name: "A", placeName: "Home", recordedAt: now)
        #expect(!m.isStale(now: now.addingTimeInterval(299)))
        #expect(m.isStale(now: now.addingTimeInterval(300)))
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
        WatchSnapshotStorage.save(try snapshot.encoded(), to: defaults)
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
