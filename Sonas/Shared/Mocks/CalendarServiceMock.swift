import Foundation

// MARK: - CalendarServiceMock (T029)

// Returns fixture CalendarEvent data.
// Active when USE_MOCK_CALENDAR=1 environment variable is set.

final class CalendarServiceMock: CalendarServiceProtocol, @unchecked Sendable {
    private(set) var isGoogleConnected: Bool = true
    private(set) var needsGoogleReconnect: Bool = false

    func fetchUpcomingEvents(hours _: Int = 48) async throws -> [CalendarEvent] {
        Self.fixtures
    }

    func connectGoogleAccount() async throws {
        isGoogleConnected = true
        needsGoogleReconnect = false
    }

    func disconnectGoogleAccount() async {
        isGoogleConnected = false
        // As the real service: once signed out there is nothing to reconnect.
        needsGoogleReconnect = false
    }

    // MARK: Fixtures

    /// Now shifted by `value` of `component`; falls back to now if the calendar cannot compute it.
    private static func fromNow(_ component: Calendar.Component, _ value: Int) -> Date {
        Calendar.current.date(byAdding: component, value: value, to: .now) ?? .now
    }

    static let fixtures: [CalendarEvent] = [
        CalendarEvent(
            id: "mock-event-1",
            title: "Family Dinner",
            startDate: CalendarServiceMock.fromNow(.hour, 3),
            endDate: CalendarServiceMock.fromNow(.hour, 5),
            isAllDay: false,
            calendarName: "Family",
            source: .iCloud,
            attendees: ["Alice", "Bob", "Carol"],
            calendarColorHex: "#4A90E2",
        ),
        CalendarEvent(
            id: "mock-event-2",
            title: "School Run",
            startDate: CalendarServiceMock.fromNow(.hour, 8),
            endDate: CalendarServiceMock.fromNow(.hour, 9),
            isAllDay: false,
            calendarName: "Personal",
            source: .google,
            attendees: [],
            calendarColorHex: "#34A853",
        ),
        CalendarEvent(
            id: "mock-event-3",
            title: "Weekend Hiking",
            startDate: CalendarServiceMock.fromNow(.day, 1),
            endDate: CalendarServiceMock.fromNow(.day, 1)
                .addingTimeInterval(14400),
            isAllDay: false,
            calendarName: "Family",
            source: .iCloud,
            attendees: ["Alice", "Bob"],
            calendarColorHex: "#4A90E2",
        )
    ]
}
