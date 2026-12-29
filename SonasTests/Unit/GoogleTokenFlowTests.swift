import Foundation
@testable import Sonas
import Testing

// MARK: - GoogleTokenFlowStub

/// Answers both Google hosts the Apple TV talks to: the token endpoint and the Calendar API, and counts the
/// requests to each. Separate from the other Google stubs so suites running in parallel don't share its state.
final class GoogleTokenFlowStub: URLProtocol, @unchecked Sendable {
    struct Reply {
        var status = 200
        var body = "{}"
    }

    nonisolated(unsafe) static var tokenReply = Reply()
    /// When true, the token request fails the way it does offline.
    nonisolated(unsafe) static var tokenTransportFails = false
    nonisolated(unsafe) static var apiReplies: [String: Reply] = [:]
    nonisolated(unsafe) static var tokenRequests = 0
    nonisolated(unsafe) static var apiRequests = 0

    static func reset(token: Reply, api: [String: Reply] = [:]) {
        tokenReply = token
        tokenTransportFails = false
        apiReplies = api
        tokenRequests = 0
        apiRequests = 0
    }

    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let reply: Reply
        if url.host == "oauth2.googleapis.com" {
            Self.tokenRequests += 1
            if Self.tokenTransportFails {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }
            reply = Self.tokenReply
        } else {
            Self.apiRequests += 1
            reply = Self.apiReplies[url.path] ?? Reply(status: 404)
        }
        guard let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)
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

/// The refresh token the iPhone has published, which a test can change mid-way.
private final class PublishedRefreshToken: @unchecked Sendable {
    var value: String?

    init(_ value: String?) {
        self.value = value
    }
}

// MARK: - GoogleTokenFlowTests

/// The Apple TV's Google path: `GoogleCalendarClient.fetchEvents(from:to:)` with a token minted from the
/// refresh token the iPhone or Mac published.
@Suite("Google token flow on Apple TV", .serialized)
struct GoogleTokenFlowTests {
    private static let listPath = "/calendar/v3/users/me/calendarList"
    private static let primaryEventsPath = "/calendar/v3/calendars/primary/events"
    private static let freshToken = GoogleTokenFlowStub.Reply(body: #"{"access_token":"at-1","expires_in":3600}"#)

    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GoogleTokenFlowStub.self]
        return URLSession(configuration: config)
    }

    private func makeProvider(refreshToken: PublishedRefreshToken) -> GoogleAccessTokenProvider {
        GoogleAccessTokenProvider(
            session: session(),
            clientID: { "client-123.apps.googleusercontent.com" },
            refreshToken: { refreshToken.value }
        )
    }

    private func makeClient(refreshToken: String? = "rt-1") -> GoogleCalendarClient {
        GoogleCalendarClient(session: session(), tokenProvider: makeProvider(refreshToken: .init(refreshToken)))
    }

    private func fetch(with client: GoogleCalendarClient) async throws -> [CalendarEvent] {
        try await client.fetchEvents(from: .now, to: .now.addingTimeInterval(172_800))
    }

    /// The error `body` throws, if it is a `CalendarServiceError`.
    private func calendarError(_ body: () async throws -> Void) async -> CalendarServiceError? {
        do {
            try await body()
            return nil
        } catch {
            return error as? CalendarServiceError
        }
    }

    @Test
    func `given Google refuses the refresh token when events load then the error asks to reconnect`() async {
        GoogleTokenFlowStub.reset(token: .init(status: 400, body: #"{"error":"invalid_grant"}"#))
        let client = makeClient()

        let error = await calendarError { _ = try await fetch(with: client) }

        guard case .googleAuthFailed? = error else {
            Issue.record("Expected googleAuthFailed, got \(String(describing: error))")
            return
        }
        #expect(GoogleTokenFlowStub.apiRequests == 0)
    }

    @Test
    func `given the token request fails offline when events load then it is a fetch failure, not a reconnect`(
    ) async {
        GoogleTokenFlowStub.reset(token: Self.freshToken)
        GoogleTokenFlowStub.tokenTransportFails = true
        let client = makeClient()

        let error = await calendarError { _ = try await fetch(with: client) }

        guard case .fetchFailed? = error else {
            Issue.record("Expected fetchFailed, got \(String(describing: error))")
            return
        }
    }

    @Test
    func `given the API refuses the access token when events load again then a new token is minted`() async {
        GoogleTokenFlowStub.reset(token: Self.freshToken, api: [Self.listPath: .init(status: 401)])
        let client = makeClient()

        let first = await calendarError { _ = try await fetch(with: client) }
        let second = await calendarError { _ = try await fetch(with: client) }

        guard case .googleAuthFailed? = first, case .googleAuthFailed? = second else {
            Issue.record("Expected googleAuthFailed twice, got \(String(describing: [first, second]))")
            return
        }
        #expect(GoogleTokenFlowStub.tokenRequests == 2, "The refused token must not be reused from the cache")
    }

    @Test
    func `given no refresh token is published when events load then it asks to connect without a request`() async {
        GoogleTokenFlowStub.reset(token: Self.freshToken)
        let client = makeClient(refreshToken: nil)

        let error = await calendarError { _ = try await fetch(with: client) }

        guard case .googleAuthFailed? = error else {
            Issue.record("Expected googleAuthFailed, got \(String(describing: error))")
            return
        }
        #expect(GoogleTokenFlowStub.tokenRequests == 0)
        #expect(GoogleTokenFlowStub.apiRequests == 0)
    }

    @Test
    func `given a working token when events load then the primary calendar's events come back`() async throws {
        GoogleTokenFlowStub.reset(token: Self.freshToken, api: [
            Self.listPath: .init(body: #"{"items": []}"#),
            Self.primaryEventsPath: .init(body: """
            {"items": [{"id": "dentist", "summary": "Dentist",
              "start": {"dateTime": "2026-12-22T09:00:00Z"}, "end": {"dateTime": "2026-12-22T10:00:00Z"}}]}
            """)
        ])

        let events = try await fetch(with: makeClient())

        #expect(events.map(\.id) == ["dentist"])
    }

    // MARK: Access token cache (tv-11)

    @Test
    func `given the iPhone publishes a new refresh token when a token is asked for then the cache is not used`(
    ) async throws {
        GoogleTokenFlowStub.reset(token: Self.freshToken)
        let published = PublishedRefreshToken("rt-first-account")
        let provider = makeProvider(refreshToken: published)
        _ = try await provider.accessToken()

        published.value = "rt-second-account"
        _ = try await provider.accessToken()

        #expect(GoogleTokenFlowStub.tokenRequests == 2)
    }

    @Test
    func `given the same refresh token when a token is asked for again then the cache is used`() async throws {
        GoogleTokenFlowStub.reset(token: Self.freshToken)
        let provider = makeProvider(refreshToken: PublishedRefreshToken("rt-1"))
        _ = try await provider.accessToken()

        _ = try await provider.accessToken()

        #expect(GoogleTokenFlowStub.tokenRequests == 1)
    }

    @Test
    func `given the refresh token was withdrawn when a token is asked for then it is not connected`() async throws {
        GoogleTokenFlowStub.reset(token: Self.freshToken)
        let published = PublishedRefreshToken("rt-1")
        let provider = makeProvider(refreshToken: published)
        _ = try await provider.accessToken()

        published.value = nil

        await #expect(throws: GoogleTokenError.notConnected) {
            try await provider.accessToken()
        }
    }
}
