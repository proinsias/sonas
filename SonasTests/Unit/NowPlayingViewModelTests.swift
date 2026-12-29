import Foundation
@testable import Sonas
import Testing

// MARK: - ScriptedNowPlayingService

/// Returns queued results in order; records how often it was asked.
@MainActor
private final class ScriptedNowPlayingService: NowPlayingServiceProtocol {
    var isConfigured = true
    var isConnected: Bool
    var results: [Result<NowPlayingTrack?, Error>]
    var connectError: Error?
    private(set) var fetchCount = 0

    init(connected: Bool, results: [Result<NowPlayingTrack?, Error>] = []) {
        isConnected = connected
        self.results = results
    }

    func fetchCurrentlyPlaying() async throws -> NowPlayingTrack? {
        fetchCount += 1
        return try results.isEmpty ? nil : results.removeFirst().get()
    }

    func connect(using _: @escaping SpotifyWebAuthenticator) async throws {
        if let connectError { throw connectError }
        isConnected = true
    }

    func disconnect() async {
        isConnected = false
    }
}

private let song = NowPlayingTrack(
    id: "t1", title: "Song", artistName: "Band", albumArtURL: nil, isPlaying: true, fetchedAt: .distantPast
)

// MARK: - Tests

@Suite("NowPlayingViewModel")
@MainActor
struct NowPlayingViewModelTests {
    @Test
    func `not connected shows nothing and never fetches`() async {
        let service = ScriptedNowPlayingService(connected: false, results: [.success(song)])
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())

        await vm.refresh()

        #expect(vm.track == nil)
        #expect(service.fetchCount == 0)
    }

    @Test
    func `a rate limit keeps the track and skips refreshes until the wait is over`() async {
        let service = ScriptedNowPlayingService(
            connected: true,
            results: [.success(song), .failure(SpotifyError.rateLimited(retryAfter: 60)), .success(nil)]
        )
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore()) { clock.value }

        await vm.refresh()
        await vm.refresh()
        #expect(vm.track == song)
        #expect(vm.error == nil)

        clock.value = clock.value.addingTimeInterval(30)
        await vm.refresh()
        #expect(service.fetchCount == 2)

        clock.value = clock.value.addingTimeInterval(31)
        await vm.refresh()
        #expect(service.fetchCount == 3)
        #expect(vm.track == nil)
    }

    @Test
    func `refresh picks up a client ID saved after launch`() async {
        let service = ScriptedNowPlayingService(connected: false)
        service.isConfigured = false
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())
        #expect(!vm.isConfigured)

        service.isConfigured = true
        await vm.refresh()

        #expect(vm.isConfigured)
    }

    @Test
    func `connecting loads the current track`() async {
        let service = ScriptedNowPlayingService(connected: false, results: [.success(song)])
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())

        await vm.connect { url, _ in url }

        #expect(vm.isConnected)
        #expect(vm.track == song)
        #expect(vm.error == nil)
    }

    @Test
    func `a cancelled sign-in is not an error`() async {
        let service = ScriptedNowPlayingService(connected: false)
        service.connectError = CancellationError()
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())

        await vm.connect { url, _ in url }

        #expect(!vm.isConnected)
        #expect(vm.error == nil)
    }

    @Test
    func `a failed sign-in is shown`() async {
        let service = ScriptedNowPlayingService(connected: false)
        service.connectError = SpotifyError.denied
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())

        await vm.connect { url, _ in url }

        #expect(vm.error?.title == "Couldn't Connect Spotify")
        #expect(vm.error?.isRetryable == true)
    }

    @Test
    func `revoked access asks to connect again`() async {
        let service = ScriptedNowPlayingService(
            connected: true,
            results: [.success(song), .failure(SpotifyError.revoked)]
        )
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())

        await vm.refresh()
        await vm.refresh()

        #expect(vm.track == nil)
        #expect(vm.error?.isRetryable == false)
    }

    /// A wall display shouldn't blank out on one dropped request.
    @Test
    func `a transient failure keeps the last track`() async {
        let failure = SpotifyError.requestFailed("HTTP 503")
        let service = ScriptedNowPlayingService(connected: true, results: [.success(song), .failure(failure)])
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())

        await vm.refresh()
        await vm.refresh()

        #expect(vm.track == song)
        #expect(vm.error?.isRetryable == true)
    }

    /// The panel shows a kept track's age once refreshes fail, so it is not mistaken for what plays now.
    @Test
    func `a failed refresh keeps the time of the last answer for the stale badge`() async {
        let failure = SpotifyError.requestFailed("HTTP 503")
        let service = ScriptedNowPlayingService(connected: true, results: [.success(song), .failure(failure)])
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore()) { clock.value }

        await vm.refresh()
        let answeredAt = clock.value
        clock.value = clock.value.addingTimeInterval(30)
        await vm.refresh()

        #expect(vm.track == song)
        #expect(vm.error != nil)
        #expect(vm.lastUpdated == answeredAt)
    }

    /// Another device connected Spotify; the token synced here through iCloud Keychain.
    @Test
    func `refresh picks up a connection made on another device`() async {
        let service = ScriptedNowPlayingService(connected: false, results: [.success(song)])
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())
        await vm.refresh()

        service.isConnected = true
        await vm.refresh()

        #expect(vm.isConnected)
        #expect(vm.track == song)
    }

    @Test
    func `disconnecting clears the track`() async {
        let service = ScriptedNowPlayingService(connected: true, results: [.success(song)])
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())
        await vm.refresh()

        await vm.disconnect()

        #expect(!vm.isConnected)
        #expect(vm.track == nil)
    }

    @Test
    func `the refresh loop stops when its task is cancelled`() async throws {
        let service = ScriptedNowPlayingService(connected: true)
        let vm = NowPlayingViewModel(service: service, jamLinks: InMemoryJamLinkStore())

        let loop = Task { await vm.run(every: .milliseconds(20)) }
        // Wait for the loop to have run at least twice (up to 5 s) instead of guessing a fixed delay: a
        // busy machine can make 100 ms too short.
        for _ in 0 ..< 250 where service.fetchCount < 2 {
            try await Task.sleep(for: .milliseconds(20))
        }
        loop.cancel()
        await loop.value
        let countAtCancel = service.fetchCount
        try await Task.sleep(for: .milliseconds(100))

        #expect(countAtCancel >= 2)
        #expect(service.fetchCount == countAtCancel)
    }
}

// MARK: - Jam link

@Suite("NowPlayingViewModel Jam link")
@MainActor
struct NowPlayingJamLinkTests {
    private static let jamURL = "https://open.spotify.com/socialsession/AbC123xyz"
    private static let start = Date(timeIntervalSinceReferenceDate: 5_000_000)

    @Test
    func `sharing a Jam link shows and stores it`() throws {
        let store = InMemoryJamLinkStore()
        let vm = NowPlayingViewModel(
            service: ScriptedNowPlayingService(connected: false), jamLinks: store
        ) { Self.start }

        let accepted = vm.shareJamLink(from: "Join my Jam \(Self.jamURL)")

        #expect(accepted)
        #expect(vm.jamLink?.absoluteString == Self.jamURL)
        #expect(vm.jamLinkMessage == nil)
        let url = try #require(URL(string: Self.jamURL))
        #expect(store.load() == SharedJamLink(url: url, sharedAt: Self.start))
    }

    @Test
    func `sharing text without a Jam link keeps the current link and explains`() {
        let store = InMemoryJamLinkStore()
        let vm = NowPlayingViewModel(
            service: ScriptedNowPlayingService(connected: false), jamLinks: store
        ) { Self.start }
        vm.shareJamLink(from: Self.jamURL)

        let accepted = vm.shareJamLink(from: "https://open.spotify.com/track/abc")

        #expect(!accepted)
        #expect(vm.jamLink?.absoluteString == Self.jamURL)
        #expect(vm.jamLinkMessage?.contains("isn't a Spotify Jam link") == true)
    }

    @Test
    func `clearing removes the link from the screen and the store`() {
        let store = InMemoryJamLinkStore.withFixtureLink(now: Self.start)
        let vm = NowPlayingViewModel(
            service: ScriptedNowPlayingService(connected: false), jamLinks: store
        ) { Self.start }
        #expect(vm.jamLink != nil)

        vm.clearJamLink()

        #expect(vm.jamLink == nil)
        #expect(store.load() == nil)
    }

    @Test
    func `a link shared on another device appears on refresh without Spotify connected`() async {
        let store = InMemoryJamLinkStore()
        let service = ScriptedNowPlayingService(connected: false)
        let vm = NowPlayingViewModel(service: service, jamLinks: store) { Self.start }
        #expect(vm.jamLink == nil)

        store.save(SharedJamLink(url: URL(string: Self.jamURL) ?? URL(filePath: "/"), sharedAt: Self.start))
        await vm.refresh()

        #expect(vm.jamLink?.absoluteString == Self.jamURL)
        #expect(service.fetchCount == 0)
    }

    @Test
    func `an expired link disappears on refresh`() async {
        var clock = Self.start
        let store = InMemoryJamLinkStore.withFixtureLink(now: Self.start)
        let vm = NowPlayingViewModel(
            service: ScriptedNowPlayingService(connected: false), jamLinks: store
        ) { clock }
        #expect(vm.jamLink != nil)

        clock = Self.start.addingTimeInterval(JamLink.lifetime)
        await vm.refresh()

        #expect(vm.jamLink == nil)
    }

    @Test
    func `a Spotify failure does not hide the Jam link`() async {
        let service = ScriptedNowPlayingService(connected: true, results: [.failure(SpotifyError.revoked)])
        let vm = NowPlayingViewModel(
            service: service, jamLinks: InMemoryJamLinkStore.withFixtureLink(now: Self.start)
        ) { Self.start }

        await vm.refresh()

        #expect(vm.error != nil)
        #expect(vm.jamLink != nil)
    }

    @Test
    func `a stored link that is not a Jam link is ignored`() {
        let other = SharedJamLink(url: URL(string: "https://example.com/x") ?? URL(filePath: "/"), sharedAt: Self.start)
        let vm = NowPlayingViewModel(
            service: ScriptedNowPlayingService(connected: false), jamLinks: InMemoryJamLinkStore(link: other)
        ) { Self.start }

        #expect(vm.jamLink == nil)
    }
}
