import Foundation
@testable import Sonas
import Testing

// MARK: - Fixtures

/// Trimmed from the example response in Spotify's "Get Currently Playing Track" reference.
private let trackJSON = """
{
  "is_playing": true,
  "currently_playing_type": "track",
  "item": {
    "id": "11dFghVXANMlKmJXsNCbNl",
    "name": "Cut To The Feeling",
    "type": "track",
    "artists": [{ "name": "Carly Rae Jepsen" }, { "name": "Guest" }],
    "album": {
      "name": "Cut To The Feeling",
      "images": [
        { "url": "https://i.scdn.co/image/large", "height": 640, "width": 640 },
        { "url": "https://i.scdn.co/image/small", "height": 300, "width": 300 }
      ]
    }
  }
}
"""

private let episodeJSON = """
{
  "is_playing": false,
  "currently_playing_type": "episode",
  "item": {
    "id": "ep1",
    "name": "Episode One",
    "type": "episode",
    "show": { "name": "A Podcast" },
    "images": [{ "url": "https://i.scdn.co/image/show" }]
  }
}
"""

private let localFileJSON = """
{ "is_playing": true, "item": { "id": null, "name": "Home Recording", "artists": [{ "name": "Us" }],
  "album": { "images": [] } } }
"""

// MARK: - Decoding (pure)

@Suite("SpotifyNowPlayingService decoding")
struct NowPlayingDecodingTests {
    private let fetchedAt = Date(timeIntervalSince1970: 1_700_000_000)

    @Test
    func `a track maps title, joined artists, largest artwork and playing state`() throws {
        let track = try #require(SpotifyNowPlayingService.track(from: Data(trackJSON.utf8), fetchedAt: fetchedAt))
        #expect(track == NowPlayingTrack(
            id: "11dFghVXANMlKmJXsNCbNl",
            title: "Cut To The Feeling",
            artistName: "Carly Rae Jepsen, Guest",
            albumArtURL: URL(string: "https://i.scdn.co/image/large"),
            isPlaying: true,
            fetchedAt: fetchedAt
        ))
    }

    @Test
    func `an episode shows the show name and its own artwork`() throws {
        let track = try #require(SpotifyNowPlayingService.track(from: Data(episodeJSON.utf8), fetchedAt: fetchedAt))
        #expect(track.artistName == "A Podcast")
        #expect(track.albumArtURL == URL(string: "https://i.scdn.co/image/show"))
        #expect(track.isPlaying == false)
    }

    @Test
    func `a local file without an ID uses its name and has no artwork`() throws {
        let track = try #require(
            SpotifyNowPlayingService.track(from: Data(localFileJSON.utf8), fetchedAt: fetchedAt)
        )
        #expect(track.id == "Home Recording")
        #expect(track.albumArtURL == nil)
    }

    @Test(arguments: [#"{"is_playing":true,"item":null}"#, "not json", "{}"])
    func `no item means nothing to show`(json: String) {
        #expect(SpotifyNowPlayingService.track(from: Data(json.utf8), fetchedAt: fetchedAt) == nil)
    }
}

// MARK: - Requests (stub network)

extension SpotifyNetworkTests {
    @Suite("SpotifyNowPlayingService")
    @MainActor
    struct NowPlayingServiceTests {
        private let token = TokenBox("r1")
        private let service: SpotifyNowPlayingService

        init() {
            SpotifyURLProtocolStub.reset()
            service = SpotifyNowPlayingService(
                auth: .stubbed(token: token),
                session: SpotifyURLProtocolStub.makeSession()
            )
        }

        private func grantToken(_ token: String) {
            SpotifyURLProtocolStub.enqueue(
                "accounts.spotify.com",
                json: #"{"access_token":"\#(token)","expires_in":3600}"#
            )
        }

        @Test
        func `status 200 returns the track, sent with the access token`() async throws {
            grantToken("at-1")
            SpotifyURLProtocolStub.enqueue("api.spotify.com", json: trackJSON)

            let track = try await service.fetchCurrentlyPlaying()

            #expect(track?.title == "Cut To The Feeling")
            let request = try #require(SpotifyURLProtocolStub.requests(to: "api.spotify.com").first)
            #expect(request.url.path == "/v1/me/player/currently-playing")
            // Without it Spotify sends no item while a podcast episode plays.
            #expect(request.url.query?.contains("additional_types=episode") == true)
            #expect(request.authorization == "Bearer at-1")
        }

        @Test
        func `status 204 means nothing is playing`() async throws {
            grantToken("at-1")
            SpotifyURLProtocolStub.enqueue("api.spotify.com", status: 204, json: "")
            #expect(try await service.fetchCurrentlyPlaying() == nil)
        }

        @Test
        func `status 401 refreshes the token once and retries`() async throws {
            grantToken("at-old")
            grantToken("at-new")
            SpotifyURLProtocolStub.enqueue("api.spotify.com", status: 401)
            SpotifyURLProtocolStub.enqueue("api.spotify.com", json: trackJSON)

            #expect(try await service.fetchCurrentlyPlaying()?.title == "Cut To The Feeling")
            let auths = SpotifyURLProtocolStub.requests(to: "api.spotify.com").map(\.authorization)
            #expect(auths == ["Bearer at-old", "Bearer at-new"])
        }

        @Test
        func `status 401 twice is revoked`() async {
            grantToken("at-old")
            grantToken("at-new")
            SpotifyURLProtocolStub.enqueue("api.spotify.com", status: 401)
            SpotifyURLProtocolStub.enqueue("api.spotify.com", status: 401)
            await #expect(throws: SpotifyError.revoked) {
                try await service.fetchCurrentlyPlaying()
            }
        }

        @Test
        func `status 429 asks to wait, a minute when no Retry-After is given`() async {
            grantToken("at-1")
            SpotifyURLProtocolStub.enqueue("api.spotify.com", status: 429)
            await #expect(throws: SpotifyError.rateLimited(retryAfter: 60)) {
                try await service.fetchCurrentlyPlaying()
            }
        }

        @Test
        func `connected follows the stored refresh token`() {
            #expect(service.isConnected)
            token.value = nil
            #expect(!service.isConnected)
        }
    }
}
