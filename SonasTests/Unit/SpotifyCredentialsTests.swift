import Foundation
@testable import Sonas
import Testing

// MARK: - SpotifyConfig and PKCE (pure, no network)

@Suite("Spotify sign-in pieces")
struct SpotifyPKCETests {
    @Test(arguments: [nil, "", "placeholder", "YOUR_SPOTIFY_CLIENT_ID", "$(SPOTIFY_CLIENT_ID)"])
    func `a missing or placeholder client ID is not configured`(clientID: String?) {
        #expect(SpotifyConfig(clientID: clientID) == nil)
    }

    @Test
    func `a real client ID is configured`() {
        #expect(SpotifyConfig(clientID: "0a1b2c3d")?.clientID == "0a1b2c3d")
    }

    @Test(arguments: [
        ("entered-id", "entered-id"),
        (nil, "bundled-id"),
        ("placeholder", "bundled-id")
    ] as [(String?, String)])
    func `the client ID entered in Settings wins over the built-in one`(stored: String?, expected: String) {
        #expect(SpotifyConfig.resolve(stored: stored, bundled: "bundled-id")?.clientID == expected)
    }

    @Test
    func `a placeholder built-in client ID does not hide an entered one`() {
        #expect(SpotifyConfig.resolve(stored: "entered-id", bundled: "placeholder")?.clientID == "entered-id")
    }

    @Test
    func `no real client ID anywhere is not configured`() {
        #expect(SpotifyConfig.resolve(stored: nil, bundled: "placeholder") == nil)
    }

    /// Worked example from RFC 7636 Appendix B.
    @Test
    func `challenge matches the RFC 7636 example`() {
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        #expect(SpotifyPKCE.challenge(for: verifier) == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test
    func `verifier is 64 unreserved characters`() {
        let verifier = SpotifyPKCE.makeVerifier()
        let unreserved =
            CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        #expect(verifier.count == 64)
        #expect(verifier.unicodeScalars.allSatisfy { unreserved.contains($0) })
    }

    @Test
    func `authorize URL carries the PKCE parameters`() throws {
        let url = try #require(SpotifyPKCE.authorizeURL(clientID: "cid", challenge: "chal", state: "st"))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(url.host == "accounts.spotify.com")
        #expect(url.path == "/authorize")
        #expect(query == [
            "client_id": "cid",
            "response_type": "code",
            "redirect_uri": "sonas-spotify://callback",
            "scope": "user-read-currently-playing",
            "state": "st",
            "code_challenge_method": "S256",
            "code_challenge": "chal"
        ])
    }

    @Test
    func `callback with the expected state yields the code`() throws {
        let url = try #require(URL(string: "sonas-spotify://callback?code=abc&state=s1"))
        #expect(try SpotifyPKCE.code(fromCallback: url, expectedState: "s1") == "abc")
    }

    @Test(arguments: [
        ("sonas-spotify://callback?code=abc&state=other", SpotifyError.stateMismatch),
        ("sonas-spotify://callback?code=abc", SpotifyError.stateMismatch),
        ("sonas-spotify://callback?error=access_denied&state=s1", SpotifyError.denied),
        ("sonas-spotify://callback?state=s1", SpotifyError.requestFailed("no code in callback"))
    ])
    func `bad callbacks are rejected`(callback: String, expected: SpotifyError) throws {
        let url = try #require(URL(string: callback))
        #expect(throws: expected) {
            try SpotifyPKCE.code(fromCallback: url, expectedState: "s1")
        }
    }
}

// MARK: - SpotifyAccessTokenProvider (stub network)

extension SpotifyNetworkTests {
    @Suite("SpotifyAccessTokenProvider")
    @MainActor
    struct ProviderTests {
        init() {
            SpotifyURLProtocolStub.reset()
        }

        @Test
        func `refreshes with the stored token and client ID`() async throws {
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", json: #"{"access_token":"at-1","expires_in":3600}"#)
            let token = TokenBox("refresh/one+")
            let accessToken = try await SpotifyAccessTokenProvider.stubbed(token: token).accessToken()

            #expect(accessToken == "at-1")
            let body = try #require(SpotifyURLProtocolStub.requests(to: "accounts.spotify.com").first?.body)
            #expect(body == "client_id=client-123&grant_type=refresh_token&refresh_token=refresh%2Fone%2B")
        }

        @Test
        func `caches the access token until shortly before expiry`() async throws {
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", json: #"{"access_token":"at-1","expires_in":3600}"#)
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", json: #"{"access_token":"at-2","expires_in":3600}"#)
            let clock = ClockBox(Date(timeIntervalSince1970: 1_000_000))
            let provider = SpotifyAccessTokenProvider.stubbed(token: TokenBox("r1")) { clock.value }

            #expect(try await provider.accessToken() == "at-1")
            clock.value = clock.value.addingTimeInterval(3500)
            #expect(try await provider.accessToken() == "at-1")
            // 3600 s lifetime minus the 60 s skew: at +3550 s the token is replaced.
            clock.value = clock.value.addingTimeInterval(50)
            #expect(try await provider.accessToken() == "at-2")
        }

        @Test
        func `stores a rotated refresh token`() async throws {
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"at-1","expires_in":3600,"refresh_token":"r2"}"#
            )
            let token = TokenBox("r1")
            _ = try await SpotifyAccessTokenProvider.stubbed(token: token).accessToken()
            #expect(token.value == "r2")
        }

        @Test
        func `keeps the refresh token when the response has none`() async throws {
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", json: #"{"access_token":"at-1","expires_in":3600}"#)
            let token = TokenBox("r1")
            _ = try await SpotifyAccessTokenProvider.stubbed(token: token).accessToken()
            #expect(token.saves.isEmpty)
            #expect(token.value == "r1")
        }

        @Test
        func `invalid_grant with no newer token is revoked`() async {
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", status: 400, json: #"{"error":"invalid_grant"}"#)
            await #expect(throws: SpotifyError.revoked) {
                try await SpotifyAccessTokenProvider.stubbed(token: TokenBox("r1")).accessToken()
            }
            #expect(SpotifyURLProtocolStub.requests(to: "accounts.spotify.com").count == 1)
        }

        /// Another device rotated the token, and the new one synced while this refresh was in flight.
        @Test
        func `invalid_grant retries once with a newer synced token`() async throws {
            let token = TokenBox("old")
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", status: 400, json: #"{"error":"invalid_grant"}"#)
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"at-new","expires_in":3600}"#
            )
            SpotifyURLProtocolStub.onRequest = { token.value = "new" }

            #expect(try await SpotifyAccessTokenProvider.stubbed(token: token).accessToken() == "at-new")
            let bodies = SpotifyURLProtocolStub.requests(to: "accounts.spotify.com").map(\.body)
            #expect(bodies.count == 2)
            #expect(bodies.first?.contains("refresh_token=old") == true)
            #expect(bodies.last?.contains("refresh_token=new") == true)
        }

        @Test
        func `no stored token is notConnected and makes no request`() async {
            await #expect(throws: SpotifyError.notConnected) {
                try await SpotifyAccessTokenProvider.stubbed(token: TokenBox(nil)).accessToken()
            }
            #expect(SpotifyURLProtocolStub.requests.isEmpty)
        }

        @Test
        func `no client ID is notConfigured`() async {
            await #expect(throws: SpotifyError.notConfigured) {
                try await SpotifyAccessTokenProvider.stubbed(clientID: nil, token: TokenBox("r1")).accessToken()
            }
        }

        @Test
        func `sign-in exchanges the callback code with the verifier and stores the token`() async throws {
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"at-1","expires_in":3600,"refresh_token":"r-signed-in"}"#
            )
            let token = TokenBox(nil)
            let provider = SpotifyAccessTokenProvider.stubbed(token: token)
            let challenge = URLBox()

            try await provider.signIn { url, scheme in
                // Play Spotify's part: echo the state back with a code on the app's scheme.
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let state = items.first { $0.name == "state" }?.value ?? ""
                challenge.value = items.first { $0.name == "code_challenge" }?.value
                return URL(string: "\(scheme)://callback?code=c1&state=\(state)") ?? url
            }

            #expect(token.value == "r-signed-in")
            #expect(try await provider.accessToken() == "at-1")
            let body = try #require(SpotifyURLProtocolStub.requests(to: "accounts.spotify.com").first?.body)
            let fields = Dictionary(uniqueKeysWithValues: body.split(separator: "&").map {
                let pair = $0.split(separator: "=", maxSplits: 1).map(String.init)
                return (pair[0], pair.count > 1 ? pair[1].removingPercentEncoding ?? "" : "")
            })
            #expect(fields["grant_type"] == "authorization_code")
            #expect(fields["code"] == "c1")
            #expect(fields["redirect_uri"] == "sonas-spotify://callback")
            // The verifier sent must be the one the challenge was made from.
            let verifier = try #require(fields["code_verifier"])
            #expect(SpotifyPKCE.challenge(for: verifier) == challenge.value)
        }

        /// The user disconnected Spotify (here or on another device) while an hourly refresh was in flight.
        @Test
        func `a sign-out during a refresh is not undone when the refresh answers`() async {
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"at-1","expires_in":3600,"refresh_token":"r2"}"#
            )
            let token = TokenBox("r1")
            SpotifyURLProtocolStub.onRequest = { token.value = nil }
            let provider = SpotifyAccessTokenProvider.stubbed(token: token)

            await #expect(throws: SpotifyError.notConnected) {
                try await provider.accessToken()
            }
            #expect(token.value == nil)
            #expect(token.saves.isEmpty)
            #expect(!provider.isConnected)
        }

        /// Another account was connected while a refresh of the old one was in flight.
        @Test
        func `a refresh of the previous account does not replace a newly connected one`() async {
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"at-old","expires_in":3600,"refresh_token":"r-old-2"}"#
            )
            let token = TokenBox("r-old")
            SpotifyURLProtocolStub.onRequest = { token.value = "r-new" }
            let provider = SpotifyAccessTokenProvider.stubbed(token: token)

            await #expect(throws: SpotifyError.requestFailed("the Spotify account changed during a refresh")) {
                try await provider.accessToken()
            }
            #expect(token.value == "r-new")
            #expect(token.saves.isEmpty)
        }

        @Test
        func `sign-out forgets the stored token`() async {
            let token = TokenBox("r1")
            await SpotifyAccessTokenProvider.stubbed(token: token).signOut()
            #expect(token.value == nil)
        }
    }
}

/// Captures a value from the `@Sendable` sign-in closure.
final class URLBox: @unchecked Sendable {
    var value: String?
}

// MARK: - Client ID field

@Suite("Spotify client ID field")
@MainActor
struct SpotifyClientIDFieldTests {
    @Test
    func `a 32 character hexadecimal client ID can be saved`() {
        #expect(SpotifyClientIDField.isWellFormed("0123456789abcdef0123456789ABCDEF"))
    }

    @Test(arguments: [
        "0123456789abcdef", // part of an ID
        "Client ID 0123456789abcdef0123456789abcdef", // copied with its label
        "0123456789abcdef0123456789abcdeg", // not hexadecimal
        ""
    ])
    func `anything else cannot be saved`(clientID: String) {
        #expect(!SpotifyClientIDField.isWellFormed(clientID))
    }
}
