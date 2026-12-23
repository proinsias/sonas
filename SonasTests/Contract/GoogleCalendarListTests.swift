import Foundation
@testable import Sonas
import Testing

// MARK: - GoogleCalendarRoutingStub

/// Answers each Google Calendar request by its path, so a test can give each calendar its own events.
final class GoogleCalendarRoutingStub: URLProtocol {
    struct Reply {
        var status = 200
        var body = ""
    }

    nonisolated(unsafe) static var replies: [String: Reply] = [:]

    override static func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "www.googleapis.com"
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let path = request.url?.path ?? ""
        let reply = Self.replies[path] ?? Reply(status: 404)
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

// MARK: - GoogleCalendarListTests

@Suite("Google calendar list", .serialized)
struct GoogleCalendarListTests {
    private static let listPath = "/calendar/v3/users/me/calendarList"

    private func eventsPath(_ calendarID: String) -> String {
        "/calendar/v3/calendars/\(calendarID)/events"
    }

    private func events(_ items: [(id: String, title: String)]) -> String {
        let json = items.map { item in
            """
            {"id": "\(item.id)", "summary": "\(item.title)",
             "start": {"dateTime": "2026-12-22T09:00:00Z"}, "end": {"dateTime": "2026-12-22T10:00:00Z"}}
            """
        }
        return #"{"items": [\#(json.joined(separator: ","))]}"#
    }

    private func makeClient() -> GoogleCalendarClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GoogleCalendarRoutingStub.self]
        return GoogleCalendarClient(session: URLSession(configuration: config))
    }

    private func fetch() async throws -> [CalendarEvent] {
        try await makeClient().fetchShownCalendarEvents(
            accessToken: "token", timeMin: .now, timeMax: .now.addingTimeInterval(172_800)
        )
    }

    @Test
    func `given a shared family calendar shown in Google when events load then its events are included`(
    ) async throws {
        let familyEvents = events([("recital", "Recital"), ("party", "Party")])
        GoogleCalendarRoutingStub.replies = [
            Self.listPath: .init(body: """
            {"items": [
              {"id": "me@example.com", "summary": "me@example.com", "primary": true, "selected": true},
              {"id": "family@group.calendar.google.com", "summary": "Family", "selected": true,
               "backgroundColor": "#16a765"},
              {"id": "holidays@group.v.calendar.google.com", "summary": "Holidays"}
            ]}
            """),
            eventsPath("me@example.com"): .init(body: events([("dentist", "Dentist"), ("party", "Party")])),
            eventsPath("family@group.calendar.google.com"): .init(body: familyEvents),
            eventsPath("holidays@group.v.calendar.google.com"): .init(body: events([("xmas", "Christmas")]))
        ]

        let events = try await fetch()

        #expect(Set(events.map(\.id)) == ["dentist", "party", "recital"], "Hidden calendars stay out")
        #expect(events.count == 3, "An event on two calendars appears once")
        let recital = try #require(events.first { $0.id == "recital" })
        #expect(recital.calendarName == "Family")
        #expect(recital.calendarColorHex == "#16a765")
        #expect(events.first { $0.id == "dentist" }?.calendarName == "Google Calendar")
    }

    @Test
    func `given a secondary calendar that fails when events load then the others still show`() async throws {
        GoogleCalendarRoutingStub.replies = [
            Self.listPath: .init(body: """
            {"items": [
              {"id": "me@example.com", "primary": true, "selected": true},
              {"id": "gone@group.calendar.google.com", "summary": "Old club", "selected": true}
            ]}
            """),
            eventsPath("me@example.com"): .init(body: events([("dentist", "Dentist")])),
            eventsPath("gone@group.calendar.google.com"): .init(status: 404)
        ]

        #expect(try await fetch().map(\.id) == ["dentist"])
    }

    @Test
    func `given the calendar list cannot be read when events load then the primary calendar is used`() async throws {
        GoogleCalendarRoutingStub.replies = [
            Self.listPath: .init(status: 500),
            eventsPath("primary"): .init(body: events([("dentist", "Dentist")]))
        ]

        #expect(try await fetch().map(\.id) == ["dentist"])
    }

    @Test
    func `given the token is refused when the calendar list loads then the error says to reconnect`() async {
        GoogleCalendarRoutingStub.replies = [Self.listPath: .init(status: 401)]

        await #expect(throws: CalendarServiceError.self) {
            _ = try await fetch()
        }
    }
}
