import Foundation

// MARK: - GoogleCalendarClient + one page of events

extension GoogleCalendarClient {
    /// One page of `events.list`.
    /// - Throws `CalendarServiceError.googleAuthFailed` on HTTP 401, `fetchFailed` on any other non-200: a 403,
    ///   429 or 5xx carries an error body, not events (matches `fetchCalendarList`).
    func fetchEventPage(url: URL, accessToken: String) async throws -> GoogleCalendarResponse {
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 {
            throw CalendarServiceError.googleAuthFailed(
                NSError(domain: "GoogleCalendar", code: 401, userInfo: [NSLocalizedDescriptionKey: "Token expired"]),
            )
        }
        guard status == 200 else {
            throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: status))
        }
        return try JSONDecoder().decode(GoogleCalendarResponse.self, from: data)
    }
}

// MARK: - Google Calendar REST response types

struct GoogleCalendarResponse: Decodable {
    let items: [GoogleCalendarItem]
    /// Set when more events are left; absent on the last page.
    let nextPageToken: String?
}

struct GoogleCalendarItem: Decodable {
    let id: String?
    let summary: String?
    let start: GoogleCalendarDateTime?
    let end: GoogleCalendarDateTime?
    let attendees: [GoogleCalendarAttendee]?
    /// "default" for an ordinary event; also "workingLocation", "outOfOffice", "focusTime", "birthday" and
    /// "fromGmail". `events.list` returns every type unless asked otherwise.
    let eventType: String?

    struct GoogleCalendarDateTime: Decodable {
        let dateTime: String?
        let date: String?
    }

    struct GoogleCalendarAttendee: Decodable {
        let displayName: String?
        let email: String?
    }

    /// The event, labelled with the calendar it came from.
    func toCalendarEvent(calendarName: String = "Google Calendar", colorHex: String? = nil) -> CalendarEvent {
        let startDate: Date = start.flatMap { GoogleEventDate.parse($0) } ?? .now
        let endDate: Date = end.flatMap { GoogleEventDate.parse($0) } ?? startDate
        let isAllDay = start?.dateTime == nil

        let names = (attendees ?? []).compactMap { $0.displayName ?? $0.email }

        return CalendarEvent(
            id: id ?? UUID().uuidString,
            title: summary ?? "(No title)",
            startDate: startDate,
            endDate: endDate,
            isAllDay: isAllDay,
            calendarName: calendarName,
            source: .google,
            attendees: names,
            calendarColorHex: colorHex,
        )
    }
}

// MARK: - GoogleEventDate

/// Reads the start or end of a Google Calendar event.
///
/// Timed events come as RFC 3339 with an offset and, usually, no fractional seconds
/// (`2026-12-22T09:00:00-05:00`). The parser used to require fractional seconds, so every timed Google event
/// failed to parse and was shown as starting at the moment of the fetch. All-day events come as a plain date
/// (`2026-12-25`), read as that day's midnight in the device's time zone, in the Gregorian calendar whatever
/// calendar the device uses.
enum GoogleEventDate {
    static func parse(_ value: GoogleCalendarItem.GoogleCalendarDateTime) -> Date? {
        if let dateTime = value.dateTime { return parse(dateTime: dateTime) }
        if let date = value.date { return parse(date: date) }
        return nil
    }

    static func parse(dateTime: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: dateTime) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: dateTime)
    }

    static func parse(date: String, timeZone: TimeZone = .current) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: date)
    }
}
