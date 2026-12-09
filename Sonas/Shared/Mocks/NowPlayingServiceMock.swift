import Foundation

// MARK: - NowPlayingServiceMock

@MainActor
final class NowPlayingServiceMock: NowPlayingServiceProtocol {
    let isConfigured = true
    private(set) var isConnected: Bool
    private let nothingPlaying: Bool

    init(connected: Bool = true, nothingPlaying: Bool = false) {
        isConnected = connected
        self.nothingPlaying = nothingPlaying
    }

    func fetchCurrentlyPlaying() async throws -> NowPlayingTrack? {
        guard isConnected else { throw SpotifyError.notConnected }
        return nothingPlaying ? nil : Self.fixture
    }

    func connect(using _: @escaping SpotifyWebAuthenticator) async throws {
        isConnected = true
    }

    func disconnect() async {
        isConnected = false
    }

    static let fixture = NowPlayingTrack(
        id: "mock-track-1",
        title: "Family Playlist",
        artistName: "Various Artists",
        albumArtURL: nil,
        isPlaying: true,
        fetchedAt: Date()
    )
}
