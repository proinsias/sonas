import Foundation
@testable import Sonas
import Testing

// MARK: - URLProtocol stub

/// Serves canned responses for the Google token endpoint and records the request it received.
final class GoogleTokenURLProtocolStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var statusCode = 200
    nonisolated(unsafe) static var body = Data()
    nonisolated(unsafe) static var requestCount = 0
    nonisolated(unsafe) static var lastBody: String?

    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.requestCount += 1
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 1024)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                data.append(buffer, count: read)
            }
            stream.close()
            Self.lastBody = String(data: data, encoding: .utf8)
        } else {
            Self.lastBody = request.httpBody.flatMap { String(data: $0, encoding: .utf8) }
        }
        let response = HTTPURLResponse(
            url: request.url ?? URL(fileURLWithPath: "/"),
            statusCode: Self.statusCode,
            httpVersion: nil,
            headerFields: nil
        )
        if let response { client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    static func reset(status: Int = 200, json: String = "{}") {
        statusCode = status
        body = Data(json.utf8)
        requestCount = 0
        lastBody = nil
    }
}

// MARK: - Tests

@Suite("GoogleAccessTokenProvider", .serialized)
struct GoogleAccessTokenProviderTests {
    private func makeProvider(
        clientID: String? = "client-123.apps.googleusercontent.com",
        refreshToken: String? = "refresh/abc+def",
        now: @escaping @Sendable () -> Date = { .now }
    ) -> GoogleAccessTokenProvider {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GoogleTokenURLProtocolStub.self]
        return GoogleAccessTokenProvider(
            session: URLSession(configuration: config),
            clientID: { clientID },
            refreshToken: { refreshToken },
            now: now
        )
    }

    @Test
    func `exchanges the refresh token for an access token`() async throws {
        GoogleTokenURLProtocolStub.reset(json: #"{"access_token":"at-1","expires_in":3600}"#)
        let token = try await makeProvider().accessToken()
        #expect(token == "at-1")
        let body = try #require(GoogleTokenURLProtocolStub.lastBody)
        #expect(body.contains("grant_type=refresh_token"))
        #expect(body.contains("client_id=client-123.apps.googleusercontent.com"))
        // '/' and '+' in the token must be percent-encoded, or Google reads a different token.
        #expect(body.contains("refresh_token=refresh%2Fabc%2Bdef"))
    }

    @Test
    func `caches the token until shortly before expiry`() async throws {
        GoogleTokenURLProtocolStub.reset(json: #"{"access_token":"at-1","expires_in":3600}"#)
        let clock = ClockBox(Date(timeIntervalSince1970: 1_000_000))
        let provider = makeProvider { clock.value }

        _ = try await provider.accessToken()
        clock.value = clock.value.addingTimeInterval(1800)
        _ = try await provider.accessToken()
        #expect(GoogleTokenURLProtocolStub.requestCount == 1)

        // 3600 s lifetime minus the 60 s safety skew: at +3550 s the cached token must be replaced.
        clock.value = clock.value.addingTimeInterval(1750)
        _ = try await provider.accessToken()
        #expect(GoogleTokenURLProtocolStub.requestCount == 2)
    }

    @Test
    func `invalidate forces a new exchange`() async throws {
        GoogleTokenURLProtocolStub.reset(json: #"{"access_token":"at-1","expires_in":3600}"#)
        let provider = makeProvider()
        _ = try await provider.accessToken()
        await provider.invalidate()
        _ = try await provider.accessToken()
        #expect(GoogleTokenURLProtocolStub.requestCount == 2)
    }

    @Test
    func `throws notConnected without a refresh token and makes no request`() async {
        GoogleTokenURLProtocolStub.reset()
        await #expect(throws: GoogleTokenError.notConnected) {
            try await makeProvider(refreshToken: nil).accessToken()
        }
        #expect(GoogleTokenURLProtocolStub.requestCount == 0)
    }

    @Test
    func `throws missingClientID for an absent or placeholder client ID`() async {
        GoogleTokenURLProtocolStub.reset()
        await #expect(throws: GoogleTokenError.missingClientID) {
            try await makeProvider(clientID: nil).accessToken()
        }
        await #expect(throws: GoogleTokenError.missingClientID) {
            try await makeProvider(clientID: "YOUR_GOOGLE_CLIENT_ID.apps.googleusercontent.com").accessToken()
        }
    }

    @Test
    func `maps invalid_grant to revoked`() async {
        GoogleTokenURLProtocolStub.reset(status: 400, json: #"{"error":"invalid_grant"}"#)
        await #expect(throws: GoogleTokenError.revoked) {
            try await makeProvider().accessToken()
        }
    }

    @Test
    func `other failures become requestFailed`() async {
        GoogleTokenURLProtocolStub.reset(status: 500, json: "{}")
        await #expect(throws: GoogleTokenError.requestFailed("HTTP 500")) {
            try await makeProvider().accessToken()
        }
    }

    @Test
    func `form body percent-encodes values and sorts keys`() {
        let body = OAuthForm.body(["b": "x y&z", "a": "1/2"])
        #expect(String(data: body, encoding: .utf8) == "a=1%2F2&b=x%20y%26z")
    }

    @Test
    func `form body percent-encodes non-ASCII letters and digits`() {
        let body = OAuthForm.body(["a": "café٣"])
        #expect(String(data: body, encoding: .utf8) == "a=caf%C3%A9%D9%A3")
    }
}

/// Mutable clock shared with the `@Sendable` closure handed to the provider.
final class ClockBox: @unchecked Sendable {
    var value: Date
    init(_ value: Date) {
        self.value = value
    }
}
