import Foundation
@testable import Sonas
import Testing

// MARK: - CalendarMergeTests

/// The rules `CalendarService` uses to combine the device's calendars with Google's.
@Suite("Calendar merge")
struct CalendarMergeTests {
    private static let now = Date(timeIntervalSince1970: 1_797_238_800) // 2026-12-14 09:00 UTC

    private struct Offline: Error {}

    private func event(
        _ id: String,
        title: String? = nil,
        hoursFromNow: Double,
        lasting hours: Double = 1,
        source: CalendarSource = .iCloud
    ) -> CalendarEvent {
        let start = Self.now.addingTimeInterval(hoursFromNow * 3600)
        return CalendarEvent(
            id: id, title: title ?? id, startDate: start, endDate: start.addingTimeInterval(hours * 3600),
            isAllDay: false, calendarName: "Home", source: source, attendees: [], calendarColorHex: nil
        )
    }

    // MARK: merged

    @Test
    func `given the same event on iCloud and Google when merged then one copy is kept, the first`() {
        let icloud = event("ical", title: "Dentist", hoursFromNow: 2)
        let google = event("gcal", title: "Dentist", hoursFromNow: 2, source: .google)

        let merged = CalendarMerge.merged([icloud, google], now: Self.now)

        #expect(merged.map(\.id) == ["ical"])
    }

    @Test
    func `given the same title at different starts when merged then both are kept`() {
        let morning = event("am", title: "Swim", hoursFromNow: 1)
        let evening = event("pm", title: "Swim", hoursFromNow: 9)

        #expect(CalendarMerge.merged([morning, evening], now: Self.now).map(\.id) == ["am", "pm"])
    }

    @Test
    func `given an event that ended a second ago when merged then it is dropped`() {
        let ended = event("ended", hoursFromNow: -1, lasting: 1 - 1 / 3600)
        let running = event("running", hoursFromNow: -24, lasting: 25) // started yesterday, ends in an hour

        #expect(CalendarMerge.merged([ended, running], now: Self.now).map(\.id) == ["running"])
    }

    @Test
    func `given events out of order when merged then they are sorted by start`() {
        let events = [event("c", hoursFromNow: 3), event("a", hoursFromNow: 1), event("b", hoursFromNow: 2)]

        #expect(CalendarMerge.merged(events, now: Self.now).map(\.id) == ["a", "b", "c"])
    }

    // MARK: combine

    @Test
    func `given both sources load when combined then the events are merged and nothing failed`() throws {
        let outcome = try CalendarMerge.combine(
            iCloud: .success([event("ical", hoursFromNow: 2)]),
            google: .success([event("gcal", hoursFromNow: 1, source: .google)]),
            isGoogleConnected: true,
            now: Self.now
        )

        #expect(outcome.events.map(\.id) == ["gcal", "ical"])
        #expect(!outcome.googleFailed)
    }

    @Test
    func `given Google fails when the device has events then the device events show and Google is flagged`() throws {
        let outcome = try CalendarMerge.combine(
            iCloud: .success([event("ical", hoursFromNow: 2)]),
            google: .failure(CalendarServiceError.fetchFailed(Offline())),
            isGoogleConnected: true,
            now: Self.now
        )

        #expect(outcome.events.map(\.id) == ["ical"])
        #expect(outcome.googleFailed)
    }

    @Test
    func `given Google fails when the device has no events then the Google error is thrown`() {
        #expect(throws: Offline.self) {
            _ = try CalendarMerge.combine(
                iCloud: .success([]),
                google: .failure(Offline()),
                isGoogleConnected: true,
                now: Self.now
            )
        }
    }

    @Test
    func `given no calendar permission when Google is connected then the Google events show`() throws {
        let outcome = try CalendarMerge.combine(
            iCloud: .failure(CalendarServiceError.eventKitPermissionDenied),
            google: .success([event("gcal", hoursFromNow: 1, source: .google)]),
            isGoogleConnected: true,
            now: Self.now
        )

        #expect(outcome.events.map(\.id) == ["gcal"])
        #expect(!outcome.googleFailed)
    }

    @Test
    func `given no calendar permission when Google is not connected then the permission error is thrown`() {
        // The only path that shows the panel's "enable Calendar access" message.
        let error = #expect(throws: CalendarServiceError.self) {
            _ = try CalendarMerge.combine(
                iCloud: .failure(CalendarServiceError.eventKitPermissionDenied),
                google: .success([]),
                isGoogleConnected: false,
                now: Self.now
            )
        }
        guard case .eventKitPermissionDenied? = error else {
            Issue.record("Expected eventKitPermissionDenied, got \(String(describing: error))")
            return
        }
    }

    @Test
    func `given the device calendars fail for another reason when combined then that error is thrown`() {
        #expect(throws: Offline.self) {
            _ = try CalendarMerge.combine(
                iCloud: .failure(Offline()),
                google: .success([event("gcal", hoursFromNow: 1, source: .google)]),
                isGoogleConnected: true,
                now: Self.now
            )
        }
    }
}
