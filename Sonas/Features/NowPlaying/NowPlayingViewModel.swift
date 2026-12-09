import Foundation
import Observation

// MARK: - NowPlayingViewModel

/// What the family's Spotify account is playing, for the Now Playing panel (iPhone, iPad, Mac) and
/// the Apple TV tile. Also owns connecting and disconnecting Spotify for Settings.
@Observable
@MainActor
final class NowPlayingViewModel {
    private(set) var track: NowPlayingTrack?
    private(set) var isConnected: Bool
    private(set) var isConnecting = false
    /// True until the first fetch after connecting finishes, so the panel can show placeholders.
    private(set) var isLoading = false
    private(set) var error: PanelError?

    /// False when the app has no Spotify client ID: show setup help, not a Connect button.
    var isConfigured: Bool {
        service.isConfigured
    }

    private let service: any NowPlayingServiceProtocol
    private var hasLoaded = false

    init(service: any NowPlayingServiceProtocol) {
        self.service = service
        isConnected = service.isConnected
    }

    static func makeDefault() -> NowPlayingViewModel {
        // "1": mock account, connected. "disconnected": mock account, signed out (UI tests of Connect).
        switch ProcessInfo.processInfo.environment["USE_MOCK_JAM"] {
        case "1": NowPlayingViewModel(service: NowPlayingServiceMock())
        case "disconnected": NowPlayingViewModel(service: NowPlayingServiceMock(connected: false))
        default: NowPlayingViewModel(service: SpotifyNowPlayingService())
        }
    }

    // MARK: Loading

    func refresh() async {
        // Another device may have connected or disconnected the shared account since last time.
        isConnected = service.isConnected
        guard isConnected else {
            track = nil
            error = nil
            return
        }
        if !hasLoaded { isLoading = true }
        do {
            track = try await service.fetchCurrentlyPlaying()
            error = nil
        } catch SpotifyError.revoked {
            track = nil
            error = PanelError(
                title: "Spotify Disconnected",
                message: SpotifyError.revoked.errorDescription ?? "",
                isRetryable: false
            )
        } catch {
            // Keep the last track on a transient failure; a wall display shouldn't flicker.
            self.error = PanelError(title: "Couldn't Load", message: error.localizedDescription, isRetryable: true)
        }
        hasLoaded = true
        isLoading = false
    }

    /// Refreshes now and then every `interval` until the calling task is cancelled (attach it with
    /// `.task`, so leaving the screen stops it and coming back never starts a second loop).
    func run(every interval: Duration = .seconds(30)) async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: interval)
        }
    }

    // MARK: Account

    /// Signs in to Spotify. A cancelled sign-in (`CancellationError`) is not an error.
    func connect(using authenticate: @escaping SpotifyWebAuthenticator) async {
        isConnecting = true
        defer { isConnecting = false }
        error = nil
        do {
            try await service.connect(using: authenticate)
            SonasLogger.music.info("NowPlayingViewModel: Spotify connected")
            await refresh()
        } catch is CancellationError {
            // The user closed the sign-in sheet.
        } catch {
            self.error = PanelError(
                title: "Couldn't Connect Spotify",
                message: error.localizedDescription,
                isRetryable: true
            )
        }
    }

    func disconnect() async {
        await service.disconnect()
        hasLoaded = false
        await refresh()
    }
}
