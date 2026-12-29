import Foundation

// MARK: - GoogleCalendarListEntry

/// One calendar in the user's Google Calendar list (`users/me/calendarList`).
struct GoogleCalendarListEntry: Decodable, Equatable {
    let id: String
    let summary: String?
    /// The name the user gave the calendar in their own list, if they renamed it.
    let summaryOverride: String?
    let isPrimary: Bool
    /// Whether Google Calendar itself shows this calendar's events.
    let isSelected: Bool
    let backgroundColor: String?

    /// The name shown with an event. The primary calendar's own name is the account's email address, so it keeps
    /// the label every Google event had before ("Google Calendar") unless the user renamed it.
    var displayName: String {
        if let summaryOverride { return summaryOverride }
        return isPrimary ? "Google Calendar" : summary ?? id
    }

    private enum CodingKeys: String, CodingKey {
        case id, summary, summaryOverride, backgroundColor
        case isPrimary = "primary"
        case isSelected = "selected"
    }

    /// Google leaves out `primary` and `selected` when they are false.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        summary = try container.decodeIfPresent(String.self, forKey: .summary)
        summaryOverride = try container.decodeIfPresent(String.self, forKey: .summaryOverride)
        isPrimary = try container.decodeIfPresent(Bool.self, forKey: .isPrimary) ?? false
        isSelected = try container.decodeIfPresent(Bool.self, forKey: .isSelected) ?? false
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
    }

    /// The calendars Sonas shows: the ones the user shows in Google Calendar, and always the primary one. Sonas
    /// used to read only the primary calendar, which left out shared family calendars, where most family
    /// events live.
    ///
    /// ```swift
    /// GoogleCalendarListEntry.shown(in: entries).map(\.id) // ["me@example.com", "family@group.calendar.google.com"]
    /// ```
    static func shown(in entries: [Self]) -> [Self] {
        entries.filter { $0.isPrimary || $0.isSelected }
    }
}

private struct GoogleCalendarListResponse: Decodable {
    let items: [GoogleCalendarListEntry]
    let nextPageToken: String?
}

// MARK: - GoogleCalendarClient + calendar list

extension GoogleCalendarClient {
    private static let calendarListEndpoint = "https://www.googleapis.com/calendar/v3/users/me/calendarList"
    /// Most pages of the calendar list read (250 calendars each), far more than any account has.
    static let maxCalendarListPages = 10

    /// Every calendar in the user's list, following the page token. Pages are capped, as the event pages are,
    /// so a server that keeps sending a token can't keep the panel loading for ever.
    func fetchCalendarList(accessToken: String) async throws -> [GoogleCalendarListEntry] {
        var entries: [GoogleCalendarListEntry] = []
        var pageToken: String?
        var pages = 0
        repeat {
            guard var components = URLComponents(string: Self.calendarListEndpoint) else {
                throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: -1))
            }
            components.queryItems = [URLQueryItem(name: "maxResults", value: "250")]
                + (pageToken.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            guard let url = components.url else {
                throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: -1))
            }
            var request = URLRequest(url: url)
            request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401 {
                throw CalendarServiceError.googleAuthFailed(NSError(domain: "GoogleCalendar", code: 401))
            }
            guard status == 200 else {
                throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: status))
            }
            let page = try JSONDecoder().decode(GoogleCalendarListResponse.self, from: data)
            entries += page.items
            pageToken = page.nextPageToken
            pages += 1
        } while pageToken != nil && pages < Self.maxCalendarListPages
        return entries
    }

    /// Events from every calendar the user shows in Google Calendar, each labelled with its calendar's name and
    /// colour, in no particular order. An event on two calendars (an invitation also on the family calendar)
    /// appears once.
    ///
    /// If the calendar list cannot be read, the primary calendar alone is fetched, as before. A secondary
    /// calendar that fails (removed, or no longer shared) is left out rather than failing the rest; the primary
    /// calendar failing, or the token being refused, still throws.
    func fetchShownCalendarEvents(accessToken: String, timeMin: Date, timeMax: Date) async throws
        -> [CalendarEvent] {
        let calendars: [GoogleCalendarListEntry]
        do {
            calendars = try await GoogleCalendarListEntry.shown(in: fetchCalendarList(accessToken: accessToken))
        } catch let CalendarServiceError.googleAuthFailed(error) {
            throw CalendarServiceError.googleAuthFailed(error)
        } catch {
            // Shared family calendars are left out until the list can be read again; say so in the log at least.
            SonasLogger.error(SonasLogger.calendar, "Google calendar list unavailable, primary only", error: error)
            calendars = []
        }
        guard !calendars.isEmpty else {
            return try await fetchEvents(accessToken: accessToken, timeMin: timeMin, timeMax: timeMax)
        }
        let merged = try await withThrowingTaskGroup(of: [CalendarEvent].self) { group in
            for calendar in calendars {
                group.addTask {
                    do {
                        return try await self.fetchEvents(
                            accessToken: accessToken, timeMin: timeMin, timeMax: timeMax, calendar: calendar
                        )
                    } catch {
                        if calendar.isPrimary || Self.isAuthFailure(error) { throw error }
                        SonasLogger.error(SonasLogger.calendar, "Google calendar skipped", error: error)
                        return []
                    }
                }
            }
            var all: [CalendarEvent] = []
            for try await events in group {
                all += events
            }
            return all
        }
        var seen = Set<String>()
        return merged.filter { seen.insert($0.id).inserted }
    }

    private static func isAuthFailure(_ error: Error) -> Bool {
        if case CalendarServiceError.googleAuthFailed = error { return true }
        return false
    }
}
