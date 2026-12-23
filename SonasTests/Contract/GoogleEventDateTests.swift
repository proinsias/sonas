import Foundation
@testable import Sonas
import Testing

// MARK: - GoogleEventDateTests

/// Google sends timed events as RFC 3339 with an offset and no fractional seconds. These used to fail to
/// parse, so every timed Google event showed as starting at the moment of the fetch.
@Suite("Google event dates")
struct GoogleEventDateTests {
    @Test(arguments: [
        ("2026-12-22T09:00:00-05:00", 1_797_948_000),
        ("2026-12-22T14:00:00Z", 1_797_948_000),
        ("2026-12-22T14:00:00.000Z", 1_797_948_000)
    ])
    func `given a timed event when its start is read then it is that moment`(text: String, epoch: Int) {
        #expect(GoogleEventDate.parse(dateTime: text) == Date(timeIntervalSince1970: TimeInterval(epoch)))
    }

    @Test
    func `given an all-day event when its date is read then it is midnight that day`() {
        let utc = TimeZone(identifier: "UTC") ?? .gmt
        #expect(GoogleEventDate.parse(date: "2026-12-25", timeZone: utc) == Date(timeIntervalSince1970: 1_798_156_800))
    }

    @Test
    func `given an event item when it becomes a calendar event then it keeps its time`() throws {
        let json = Data("""
        {"id": "e1", "summary": "Standup",
         "start": {"dateTime": "2026-12-22T09:00:00-05:00"}, "end": {"dateTime": "2026-12-22T09:30:00-05:00"}}
        """.utf8)
        let event = try JSONDecoder().decode(GoogleCalendarItem.self, from: json).toCalendarEvent()

        #expect(event.startDate == Date(timeIntervalSince1970: 1_797_948_000))
        #expect(event.endDate == Date(timeIntervalSince1970: 1_797_949_800))
        #expect(!event.isAllDay)
    }
}
