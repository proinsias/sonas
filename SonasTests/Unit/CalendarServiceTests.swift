import Foundation
@testable import Sonas
import Testing

// MARK: - CalendarServiceTests (T084)

@MainActor
@Suite("Calendar Service Unit Tests")
struct CalendarServiceTests {
    // MARK: - T084.1: Deduplication removes event when title+startDate match

    @Test
    func `given two events with same title and start date when merged then only one event retained`() {
        let date = Date(timeIntervalSince1970: 1_744_000_000)
        let icloudEvent = CalendarEvent(
            id: "ical-1", title: "Family Meeting",
            startDate: date, endDate: date.addingTimeInterval(3600),
            isAllDay: false, calendarName: "Family", source: .iCloud,
            attendees: [], calendarColorHex: nil,
        )
        let googleEvent = CalendarEvent(
            id: "gcal-1", title: "Family Meeting",
            startDate: date, endDate: date.addingTimeInterval(3600),
            isAllDay: false, calendarName: "Google", source: .google,
            attendees: [], calendarColorHex: nil,
        )

        // The merge CalendarService itself runs, not a copy of it.
        let deduped = CalendarMerge.merged([icloudEvent, googleEvent], now: date.addingTimeInterval(-60))

        #expect(deduped.count == 1, "Duplicate title+startDate must produce exactly 1 event")
        #expect(deduped.first?.id == "ical-1", "The first copy, the device's, is kept")
    }

    // MARK: - T084.2: Sort order ascending

    @Test
    func `given events in reverse order when merged then ascending by start date`() {
        let base = Date(timeIntervalSince1970: 1_744_000_000)
        let events = [
            CalendarEvent(
                id: "e3", title: "C", startDate: base.addingTimeInterval(7200),
                endDate: base.addingTimeInterval(10800), isAllDay: false, calendarName: "",
                source: .iCloud, attendees: [], calendarColorHex: nil,
            ),
            CalendarEvent(
                id: "e1", title: "A", startDate: base, endDate: base.addingTimeInterval(3600),
                isAllDay: false, calendarName: "", source: .iCloud, attendees: [], calendarColorHex: nil,
            ),
            CalendarEvent(
                id: "e2", title: "B", startDate: base.addingTimeInterval(3600),
                endDate: base.addingTimeInterval(7200), isAllDay: false, calendarName: "",
                source: .iCloud, attendees: [], calendarColorHex: nil,
            )
        ]
        let sorted = CalendarMerge.merged(events, now: base.addingTimeInterval(-60))
        #expect(sorted.map(\.title) == ["A", "B", "C"], "Events must be sorted ascending by startDate")
    }

    // MARK: - T084.3: isGoogleConnected == false after disconnectGoogleAccount

    @Test
    func `given connected google account when disconnected then is google connected is false`() async {
        let service = CalendarServiceMock()
        try? await service.connectGoogleAccount()
        #expect(service.isGoogleConnected, "Must be connected after connect")
        await service.disconnectGoogleAccount()
        #expect(!service.isGoogleConnected, "Must be disconnected after disconnect")
    }
}
