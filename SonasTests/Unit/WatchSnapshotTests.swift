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
