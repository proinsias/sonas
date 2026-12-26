import Foundation
@testable import Sonas
import Testing

// MARK: - GoogleCalendarRoutingStub

/// Answers each Google Calendar request by its path, so a test can give each calendar its own events. A request
/// for a later page is answered from `"<path>?pageToken=<token>"` when that key is set, and from the path otherwise.
final class GoogleCalendarRoutingStub: URLProtocol {
    struct Reply {
        var status = 200
        var body = ""
    }

    nonisolated(unsafe) static var replies: [String: Reply] = [:]

    /// Every request answered since `serve(_:)` last set the replies. Calendars load in parallel, hence the lock.
    nonisolated(unsafe) private static var recorded: [URL] = []
    nonisolated(unsafe) private static let lock = NSLock()

    /// Sets the replies and forgets earlier requests.
    static func serve(_ newReplies: [String: Reply]) {
        replies = newReplies
        lock.withLock { recorded = [] }
    }

    /// The requests to `path`, in the order they arrived.
    static func requests(to path: String) -> [URL] {
        lock.withLock { recorded.filter { $0.path == path } }
    }

    override static func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "www.googleapis.com"
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let path = request.url?.path ?? ""
        let components = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        let pageToken = components?.queryItems?.first { $0.name == "pageToken" }?.value
        let pageReply = pageToken.flatMap { Self.replies["\(path)?pageToken=\($0)"] }
        let reply = pageReply ?? Self.replies[path] ?? Reply(status: 404)
        if let url = request.url { Self.lock.withLock { Self.recorded.append(url) } }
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

    private func events(_ items: [(id: String, title: String)], nextPage: String? = nil) -> String {
        let json = items.map { item in
            """
            {"id": "\(item.id)", "summary": "\(item.title)",
             "start": {"dateTime": "2026-12-22T09:00:00Z"}, "end": {"dateTime": "2026-12-22T10:00:00Z"}}
            """
        }
        let next = nextPage.map { #", "nextPageToken": "\#($0)""# } ?? ""
        return #"{"items": [\#(json.joined(separator: ","))]\#(next)}"#
    }

    private static let primaryOnly = """
    {"items": [{"id": "me@example.com", "primary": true, "selected": true}]}
    """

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

        // Any CalendarServiceError would do for `throws: CalendarServiceError.self`; only googleAuthFailed makes the
        // panel offer Reconnect and the Apple TV drop its cached token.
        let error = await #expect(throws: CalendarServiceError.self) {
            _ = try await fetch()
        }
        guard case .googleAuthFailed? = error else {
            Issue.record("Expected googleAuthFailed, got \(String(describing: error))")
            return
        }
    }

    // MARK: Paging

    @Test
    func `given a calendar with a second page of events when events load then both pages are read`() async throws {
        let primary = eventsPath("me@example.com")
        GoogleCalendarRoutingStub.serve([
            Self.listPath: .init(body: Self.primaryOnly),
            primary: .init(body: events([("dentist", "Dentist")], nextPage: "p2")),
            "\(primary)?pageToken=p2": .init(body: events([("recital", "Recital")]))
        ])

        let events = try await fetch()

        #expect(Set(events.map(\.id)) == ["dentist", "recital"])
        let pageTokens = GoogleCalendarRoutingStub.requests(to: primary).map { url in
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            return query?.first { $0.name == "pageToken" }?.value
        }
        #expect(pageTokens == [nil, "p2"], "The second request asks for the page the first one named")
    }

    @Test
    func `given a server that always sends another page token when events load then the pages are capped`(
    ) async throws {
        let primary = eventsPath("me@example.com")
        let endless = events([("dentist", "Dentist")], nextPage: "again")
        GoogleCalendarRoutingStub.serve([
            Self.listPath: .init(body: Self.primaryOnly),
            primary: .init(body: endless),
            "\(primary)?pageToken=again": .init(body: endless)
        ])

        _ = try await fetch()

        #expect(GoogleCalendarRoutingStub.requests(to: primary).count == GoogleCalendarClient.maxEventPages)
    }

    @Test
    func `given a calendar list with a second page when events load then calendars on both pages are read`(
    ) async throws {
        GoogleCalendarRoutingStub.serve([
            Self.listPath: .init(body: """
            {"items": [{"id": "me@example.com", "primary": true, "selected": true}], "nextPageToken": "l2"}
            """),
            "\(Self.listPath)?pageToken=l2": .init(body: """
            {"items": [{"id": "family@group.calendar.google.com", "summary": "Family", "selected": true}]}
            """),
            eventsPath("me@example.com"): .init(body: events([("dentist", "Dentist")])),
            eventsPath("family@group.calendar.google.com"): .init(body: events([("recital", "Recital")]))
        ])

        let events = try await fetch()

        #expect(Set(events.map(\.id)) == ["dentist", "recital"])
    }

    @Test
    func `given a calendar list that always sends another page token when events load then the pages are capped`(
    ) async throws {
        let endless = """
        {"items": [{"id": "me@example.com", "primary": true, "selected": true}], "nextPageToken": "again"}
        """
        GoogleCalendarRoutingStub.serve([
            Self.listPath: .init(body: endless),
            "\(Self.listPath)?pageToken=again": .init(body: endless),
            eventsPath("me@example.com"): .init(body: events([("dentist", "Dentist")]))
        ])

        let events = try await fetch()

        let listRequests = GoogleCalendarRoutingStub.requests(to: Self.listPath)
        #expect(listRequests.count == GoogleCalendarClient.maxCalendarListPages)
        #expect(events.map(\.id) == ["dentist"], "A calendar listed on every page still shows each event once")
    }

    @Test
    func `given a calendar id with a hash when events load then that calendar is still read`() async throws {
        let holidays = "en.usa#holiday@group.v.calendar.google.com"
        GoogleCalendarRoutingStub.serve([
            Self.listPath: .init(body: """
            {"items": [
              {"id": "me@example.com", "primary": true, "selected": true},
              {"id": "\(holidays)", "summary": "Holidays", "selected": true}
            ]}
            """),
            eventsPath("me@example.com"): .init(body: events([])),
            eventsPath(holidays): .init(body: events([("xmas", "Christmas")]))
        ])

        #expect(try await fetch().map(\.id) == ["xmas"])
    }
}
