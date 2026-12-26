import Foundation
@testable import Sonas
import Testing

// MARK: - Overlapping refreshes (stub network)

extension SpotifyNetworkTests {
    @Suite("SpotifyAccessTokenProvider overlapping refreshes")
    @MainActor
    struct SpotifyRefreshCoalescingTests {
        init() {
            SpotifyURLProtocolStub.reset()
        }

        /// The 30 s Now Playing poll and a pull-to-refresh can both find the access token expired. When Spotify
        /// rotates the refresh token, a second request made with the old one used to fail as "account changed".
        @Test
        func `given two callers and an expired token when the refresh rotates it then both get it`() async throws {
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"at-1","expires_in":3600,"refresh_token":"r2"}"#
            )
            // A second answer, so that a second request (the old behaviour) would get as far as the
            // account-changed check instead of failing on an empty queue.
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"at-2","expires_in":3600,"refresh_token":"r3"}"#
            )
            // Hold the first answer back long enough for the second caller to arrive while it is in flight.
            SpotifyURLProtocolStub.onRequest = { Thread.sleep(forTimeInterval: 0.2) }
            let token = TokenBox("r1")
            let provider = SpotifyAccessTokenProvider.stubbed(token: token)

            async let first = provider.accessToken()
            async let second = provider.accessToken()
            let tokens = try await [first, second]

            #expect(tokens == ["at-1", "at-1"])
            #expect(SpotifyURLProtocolStub.requests(to: "accounts.spotify.com").count == 1)
            #expect(token.value == "r2")
            #expect(token.saves == ["r2"])
        }

        @Test
        func `given a refresh that failed when asked again then a new refresh is made`() async throws {
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", status: 500)
            SpotifyURLProtocolStub.enqueue("accounts.spotify.com", json: #"{"access_token":"at-1","expires_in":3600}"#)
            let provider = SpotifyAccessTokenProvider.stubbed(token: TokenBox("r1"))

            await #expect(throws: SpotifyError.self) {
                try await provider.accessToken()
            }
            #expect(try await provider.accessToken() == "at-1")
            #expect(SpotifyURLProtocolStub.requests(to: "accounts.spotify.com").count == 2)
        }
    }
}
