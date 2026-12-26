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
    /// When Spotify last answered. With `error` set and a `track` kept, the panel shows the track's age.
    private(set) var lastUpdated: Date?
    /// The Jam link someone shared to Sonas, until it expires. Independent of Spotify sign-in and of
    /// `track` and `error`, so a Spotify failure never hides the QR code.
    private(set) var jamLink: URL?
    /// Why the last attempt to share a Jam link was refused; cleared by the next successful one.
    private(set) var jamLinkMessage: String?

    /// False when the app has no Spotify client ID: show setup help, not a Connect button. Read from the
    /// service again on each `refresh()`, since the ID can be saved in Settings or arrive from another device.
    private(set) var isConfigured: Bool

    private let service: any NowPlayingServiceProtocol
    private let jamLinks: any JamLinkStoring
    private let now: () -> Date
    private var hasLoaded = false
    /// Set after Spotify answers 429: `refresh()` skips the request until then, so the 30-second poll
    /// (and the Apple TV's minute loop) back off instead of asking again straight away.
    private var rateLimitedUntil: Date?

    init(
        service: any NowPlayingServiceProtocol,
        jamLinks: any JamLinkStoring,
        now: @escaping () -> Date = Date.init
    ) {
        self.service = service
        self.jamLinks = jamLinks
        self.now = now
        isConnected = service.isConnected
        isConfigured = service.isConfigured
        jamLink = currentJamLink()
    }

    static func makeDefault() -> NowPlayingViewModel {
        // "1": mock account, connected. "disconnected": mock account, signed out (UI tests of Connect).
        // "jam": mock account, connected, with a shared Jam link (UI tests of the QR code).
        switch ProcessInfo.processInfo.environment["USE_MOCK_JAM"] {
        case "1": NowPlayingViewModel(service: NowPlayingServiceMock(), jamLinks: InMemoryJamLinkStore())
        case "disconnected":
            NowPlayingViewModel(service: NowPlayingServiceMock(connected: false), jamLinks: InMemoryJamLinkStore())
        case "jam":
            NowPlayingViewModel(service: NowPlayingServiceMock(), jamLinks: InMemoryJamLinkStore.withFixtureLink())
        default: NowPlayingViewModel(service: SpotifyNowPlayingService(), jamLinks: KeychainJamLinkStore())
        }
    }

    // MARK: Loading

    func refresh() async {
        // Before the sign-in check: sharing a Jam link needs no Spotify account.
        jamLink = currentJamLink()
        // Another device may have connected or disconnected the shared account since last time.
        isConfigured = service.isConfigured
        isConnected = service.isConnected
        guard isConnected else {
            track = nil
            error = nil
            lastUpdated = nil
            return
        }
        if let rateLimitedUntil, now() < rateLimitedUntil { return }
        rateLimitedUntil = nil
        if !hasLoaded { isLoading = true }
        do {
            track = try await service.fetchCurrentlyPlaying()
            error = nil
            lastUpdated = now()
        } catch let SpotifyError.rateLimited(retryAfter) {
            // Keep the last track and say nothing: the panel catches up once the wait is over.
            rateLimitedUntil = now().addingTimeInterval(retryAfter)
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

    // MARK: Jam link

    /// Stores the Jam link in `text` (the bare link or a message containing it) and shows it.
    /// Returns false, with `jamLinkMessage` set, when `text` has no Jam link.
    @discardableResult
    func shareJamLink(from text: String) -> Bool {
        guard let url = JamLink.parse(text) else {
            jamLinkMessage = "That isn't a Spotify Jam link. In Spotify, start a Jam and copy its link."
            return false
        }
        jamLinks.save(SharedJamLink(url: url, sharedAt: now()))
        jamLink = url
        jamLinkMessage = nil
        return true
    }

    func clearJamLink() {
        jamLinks.save(nil)
        jamLink = nil
        jamLinkMessage = nil
    }

    private func currentJamLink() -> URL? {
        // Parsed again: the keychain also syncs from other devices, so don't trust what's stored.
        guard let shared = jamLinks.load(), !shared.isExpired(at: now()) else { return nil }
        return JamLink.parse(shared.url.absoluteString)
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
