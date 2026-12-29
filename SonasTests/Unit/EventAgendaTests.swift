import Foundation
@testable import Sonas
import Testing

@Suite("EventAgenda")
struct EventAgendaTests {
    /// Monday 2026-12-14 09:00 UTC, in a fixed English calendar so weekday names are stable.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    private static let now = Date(timeIntervalSince1970: 1_797_238_800) // 2026-12-14 09:00 UTC

    private func event(
        _ id: String,
        hoursFromNow: Double,
        lasting hours: Double = 1,
        allDay: Bool = false,
    ) -> CalendarEvent {
        let start = Self.now.addingTimeInterval(hoursFromNow * 3600)
        return CalendarEvent(
            id: id, title: id, startDate: start, endDate: start.addingTimeInterval(hours * 3600),
            isAllDay: allDay, calendarName: "Home", source: .iCloud, attendees: [], calendarColorHex: nil,
        )
    }

    private func titles(_ items: [AgendaItem]) -> [String] {
        items.map {
            switch $0 {
            case let .header(_, title): "# \(title)"
            case let .event(event): event.id
            }
        }
    }

    @Test
    func `groups events under today, tomorrow and a weekday`() {
        let events = [
            event("a", hoursFromNow: 1), // Mon 10:00
            event("b", hoursFromNow: 20), // Tue 05:00
            event("c", hoursFromNow: 50) // Wed 11:00
        ]
        let items = EventAgenda.items(for: events, now: Self.now, calendar: Self.calendar)
        #expect(titles(items) == ["# Today", "a", "# Tomorrow", "b", "# Wednesday", "c"])
    }

    @Test
    func `given events still running from an earlier day when grouped then they are listed under today`() {
        let events = [
            event("break", hoursFromNow: -57, lasting: 240, allDay: true), // since Saturday, all day
            event("overnight", hoursFromNow: -10, lasting: 12), // Sunday 23:00 to Monday 11:00
            event("a", hoursFromNow: 1),
            event("b", hoursFromNow: 20)
        ]
        let items = EventAgenda.items(for: events, now: Self.now, calendar: Self.calendar)
        #expect(titles(items) == ["# Today", "break", "overnight", "a", "# Tomorrow", "b"])
    }

    @Test
    func `sorts by start before grouping`() {
        let events = [event("late", hoursFromNow: 5), event("early", hoursFromNow: 1)]
        let items = EventAgenda.items(for: events, now: Self.now, calendar: Self.calendar)
        #expect(titles(items) == ["# Today", "early", "late"])
    }

    @Test
    func `row budget counts headers`() {
        let events = [event("a", hoursFromNow: 1), event("b", hoursFromNow: 2), event("c", hoursFromNow: 3)]
        let items = EventAgenda.items(for: events, now: Self.now, calendar: Self.calendar, rowBudget: 3)
        #expect(titles(items) == ["# Today", "a", "b"])
    }

    @Test
    func `row budget never leaves a header without an event`() {
        let events = [event("a", hoursFromNow: 1), event("b", hoursFromNow: 20)]
        let items = EventAgenda.items(for: events, now: Self.now, calendar: Self.calendar, rowBudget: 2)
        #expect(titles(items) == ["# Today", "a"])
    }

    @Test
    func `no events gives no items`() {
        #expect(EventAgenda.items(for: [], now: Self.now, calendar: Self.calendar).isEmpty)
    }

    @Test
    func `next event skips all day and finished events`() {
        let events = [
            event("holiday", hoursFromNow: -9, lasting: 24, allDay: true),
            event("done", hoursFromNow: -3, lasting: 1),
            event("soon", hoursFromNow: 2)
        ]
        #expect(EventAgenda.nextEvent(in: events, now: Self.now)?.id == "soon")
    }

    @Test(arguments: [
        (-0.5, "Now"), // started 30 minutes ago, still running
        (0.4, "in 24 min"), // 0.4 h = 24 min
        (1.0, "in 60 min"), // exactly at the window edge
        (1.01, nil as String?) // just past it
    ])
    func `badge reads now or minutes until start`(hoursFromNow: Double, expected: String?) {
        let next = event("e", hoursFromNow: hoursFromNow)
        #expect(EventAgenda.badge(for: next, now: Self.now) == expected)
    }

    @Test
    func `badge rounds a part minute up`() {
        let start = Self.now.addingTimeInterval(61)
        let next = CalendarEvent(
            id: "e", title: "e", startDate: start, endDate: start.addingTimeInterval(600), isAllDay: false,
            calendarName: "Home", source: .iCloud, attendees: [], calendarColorHex: nil,
        )
        #expect(EventAgenda.badge(for: next, now: Self.now) == "in 2 min")
    }

    @Test
    func `all day events get no badge`() {
        let holiday = event("h", hoursFromNow: -1, lasting: 24, allDay: true)
        #expect(EventAgenda.badge(for: holiday, now: Self.now) == nil)
    }

    @Test
    func `placeholder events fill a three row card with a header and two events`() {
        let items = EventAgenda.items(
            for: CalendarEvent.placeholders(now: Self.now),
            now: Self.now,
            calendar: Self.calendar,
            rowBudget: 3,
        )
        #expect(titles(items) == ["# Today", "placeholder-1", "placeholder-2"])
    }
}
