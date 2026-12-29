import Foundation

// MARK: - NowPlayingServiceProtocol

@MainActor
protocol NowPlayingServiceProtocol: AnyObject {
    /// False when the app has no Spotify client ID, so connecting cannot work.
    var isConfigured: Bool { get }
    /// True once someone on this Apple ID has connected Spotify (the token syncs to every device).
    var isConnected: Bool { get }
    /// The track playing now, or nil when nothing is playing.
    func fetchCurrentlyPlaying() async throws -> NowPlayingTrack?
    /// Signs in to Spotify. Not available on Apple TV, which uses the account connected elsewhere.
    func connect(using authenticate: @escaping SpotifyWebAuthenticator) async throws
    func disconnect() async
}

// MARK: - SpotifyNowPlayingService

/// Reads `GET /v1/me/player/currently-playing` from the Spotify Web API.
/// https://developer.spotify.com/documentation/web-api/reference/get-the-users-currently-playing-track
@MainActor
final class SpotifyNowPlayingService: NowPlayingServiceProtocol {
    private let auth: SpotifyAccessTokenProvider
    private let session: URLSession

    init(auth: SpotifyAccessTokenProvider = .shared, session: URLSession = .shared) {
        self.auth = auth
        self.session = session
    }

    var isConfigured: Bool {
        auth.isConfigured
    }

    var isConnected: Bool {
        auth.isConnected
    }

    /// Seconds to wait after a 429 that names no `Retry-After`.
    static let defaultRetryAfter: TimeInterval = 60

    func fetchCurrentlyPlaying() async throws -> NowPlayingTrack? {
        var (data, response) = try await get(token: auth.accessToken())
        if response?.statusCode == 401 {
            // The cached access token was revoked early: refresh once and retry.
            await auth.invalidate()
            (data, response) = try await get(token: auth.accessToken())
        }
        let status = response?.statusCode ?? -1
        switch status {
        case 200: return Self.track(from: data, fetchedAt: .now)
        case 204: return nil // Nothing is playing.
        case 401: throw SpotifyError.revoked
        case 429:
            // https://developer.spotify.com/documentation/web-api/concepts/rate-limits
            let retryAfter = response?.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
            throw SpotifyError.rateLimited(retryAfter: retryAfter ?? Self.defaultRetryAfter)
        default: throw SpotifyError.requestFailed("HTTP \(status)")
        }
    }

    func connect(using authenticate: @escaping SpotifyWebAuthenticator) async throws {
        try await auth.signIn(authenticate: authenticate)
    }

    func disconnect() async {
        await auth.signOut()
    }

    private func get(token: String) async throws -> (Data, HTTPURLResponse?) {
        // Without `additional_types=episode` Spotify answers `item: null` while a podcast plays, so episodes
        // showed as "Nothing Playing".
        guard let url = URL(string: "https://api.spotify.com/v1/me/player/currently-playing?additional_types=episode")
        else {
            throw SpotifyError.requestFailed("bad URL")
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        do {
            let (data, response) = try await session.data(for: request)
            return (data, response as? HTTPURLResponse)
        } catch {
            throw SpotifyError.requestFailed(error.localizedDescription)
        }
    }

    // MARK: Decoding

    /// The track in a currently-playing response, or nil when there is no item (an ad, or a
    /// private session). Podcast episodes show the show's name in place of the artist.
    nonisolated static func track(from data: Data, fetchedAt: Date) -> NowPlayingTrack? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let response = try? decoder.decode(SpotifyCurrentlyPlaying.self, from: data),
              let item = response.item
        else { return nil }

        let artists = item.artists?.map(\.name).joined(separator: ", ")
        return NowPlayingTrack(
            id: item.id ?? item.name,
            title: item.name,
            artistName: artists ?? item.show?.name ?? "",
            albumArtURL: (item.album?.images ?? item.images)?.first?.url,
            isPlaying: response.isPlaying,
            fetchedAt: fetchedAt
        )
    }
}

// MARK: - Currently-playing payload

private struct SpotifyCurrentlyPlaying: Decodable {
    let isPlaying: Bool
    let item: SpotifyPlayingItem?

    enum CodingKeys: String, CodingKey {
        case isPlaying, item
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isPlaying = try container.decodeIfPresent(Bool.self, forKey: .isPlaying) ?? false
        item = try container.decodeIfPresent(SpotifyPlayingItem.self, forKey: .item)
    }
}

private struct SpotifyPlayingItem: Decodable {
    /// Nil for local files.
    let id: String?
    let name: String
    let artists: [SpotifyNamed]?
    let album: SpotifyAlbum?
    let show: SpotifyNamed?
    let images: [SpotifyArtwork]?
}

private struct SpotifyNamed: Decodable {
    let name: String
}

private struct SpotifyAlbum: Decodable {
    let images: [SpotifyArtwork]
}

private struct SpotifyArtwork: Decodable {
    let url: URL
}
