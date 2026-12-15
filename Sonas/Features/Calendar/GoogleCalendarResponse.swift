import Foundation

// MARK: - Google Calendar REST response types

struct GoogleCalendarResponse: Decodable {
    let items: [GoogleCalendarItem]
}

struct GoogleCalendarItem: Decodable {
    let id: String?
    let summary: String?
    let start: GoogleCalendarDateTime?
    let end: GoogleCalendarDateTime?
    let attendees: [GoogleCalendarAttendee]?

    struct GoogleCalendarDateTime: Decodable {
        let dateTime: String?
        let date: String?
    }

    struct GoogleCalendarAttendee: Decodable {
        let displayName: String?
        let email: String?
    }

    func toCalendarEvent() -> CalendarEvent {
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let startDate: Date = {
            if let dateTime = start?.dateTime { return isoFormatter.date(from: dateTime) ?? .now }
            if let date = start?.date { return dateFormatter.date(from: date) ?? .now }
            return .now
        }()
        let endDate: Date = {
            if let dateTime = end?.dateTime { return isoFormatter.date(from: dateTime) ?? startDate }
            if let date = end?.date { return dateFormatter.date(from: date) ?? startDate }
            return startDate
        }()
        let isAllDay = start?.dateTime == nil

        let names = (attendees ?? []).compactMap { $0.displayName ?? $0.email }

        return CalendarEvent(
            id: id ?? UUID().uuidString,
            title: summary ?? "(No title)",
            startDate: startDate,
            endDate: endDate,
            isAllDay: isAllDay,
            calendarName: "Google Calendar",
            source: .google,
            attendees: names,
            calendarColorHex: nil,
        )
    }
}
