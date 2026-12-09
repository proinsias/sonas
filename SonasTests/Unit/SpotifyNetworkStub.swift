import Foundation
@testable import Sonas
import Testing

// MARK: - SpotifyNetworkTests

/// Parent suite for every test that talks to `SpotifyURLProtocolStub`. The stub's state is static,
/// so `.serialized` here (inherited by the nested suites in other files) keeps them from racing.
@Suite("Spotify network", .serialized)
@MainActor
enum SpotifyNetworkTests {}

// MARK: - SpotifyURLProtocolStub

/// Serves queued replies per host (`accounts.spotify.com`, `api.spotify.com`) and records requests.
final class SpotifyURLProtocolStub: URLProtocol {
    struct Reply {
        let status: Int
        let body: String
    }

    struct Recorded {
        let url: URL
        let body: String
        let authorization: String?
    }

    nonisolated(unsafe) static var replies: [String: [Reply]] = [:]
    nonisolated(unsafe) static var requests: [Recorded] = []
    /// Runs as each request arrives, before the reply (for example to change state mid-flight).
    nonisolated(unsafe) static var onRequest: (() -> Void)?

    static func reset() {
        replies = [:]
        requests = []
        onRequest = nil
    }

    /// Queues `json` for the next request to `host`. Requests past the queue get HTTP 500.
    static func enqueue(_ host: String, status: Int = 200, json: String = "{}") {
        replies[host, default: []].append(Reply(status: status, body: json))
    }

    static func requests(to host: String) -> [Recorded] {
        requests.filter { $0.url.host == host }
    }

    static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SpotifyURLProtocolStub.self]
        return URLSession(configuration: config)
    }

    override static func canInit(with _: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let url = request.url ?? URL(fileURLWithPath: "/")
        Self.requests.append(Recorded(
            url: url,
            body: Self.bodyString(of: request),
            authorization: request.value(forHTTPHeaderField: "Authorization")
        ))
        Self.onRequest?()
        let host = url.host ?? ""
        var queue = Self.replies[host] ?? []
        let reply = queue.isEmpty ? Reply(status: 500, body: "{}") : queue.removeFirst()
        Self.replies[host] = queue
        if let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func bodyString(of request: URLRequest) -> String {
        if let body = request.httpBody { return String(data: body, encoding: .utf8) ?? "" }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

// MARK: - TokenBox

/// The keychain stand-in handed to `SpotifyAccessTokenProvider` in tests.
final class TokenBox: @unchecked Sendable {
    var value: String?
    private(set) var saves: [String?] = []

    init(_ value: String?) {
        self.value = value
    }

    func save(_ newValue: String?) {
        saves.append(newValue)
        value = newValue
    }
}

extension SpotifyAccessTokenProvider {
    /// A provider on the stub network with an in-memory refresh token.
    static func stubbed(
        clientID: String? = "client-123",
        token: TokenBox,
        now: @escaping @Sendable () -> Date = { .now }
    ) -> SpotifyAccessTokenProvider {
        SpotifyAccessTokenProvider(
            session: SpotifyURLProtocolStub.makeSession(),
            config: { SpotifyConfig(clientID: clientID) },
            loadRefreshToken: { token.value },
            saveRefreshToken: { token.save($0) },
            now: now
        )
    }
}
