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
        let vm = NowPlayingViewModel(service: service)

        await vm.refresh()

        #expect(vm.track == nil)
        #expect(service.fetchCount == 0)
    }

    @Test
    func `connecting loads the current track`() async {
        let service = ScriptedNowPlayingService(connected: false, results: [.success(song)])
        let vm = NowPlayingViewModel(service: service)

        await vm.connect { url, _ in url }

        #expect(vm.isConnected)
        #expect(vm.track == song)
        #expect(vm.error == nil)
    }

    @Test
    func `a cancelled sign-in is not an error`() async {
        let service = ScriptedNowPlayingService(connected: false)
        service.connectError = CancellationError()
        let vm = NowPlayingViewModel(service: service)

        await vm.connect { url, _ in url }

        #expect(!vm.isConnected)
        #expect(vm.error == nil)
    }

    @Test
    func `a failed sign-in is shown`() async {
        let service = ScriptedNowPlayingService(connected: false)
        service.connectError = SpotifyError.denied
        let vm = NowPlayingViewModel(service: service)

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
        let vm = NowPlayingViewModel(service: service)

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
        let vm = NowPlayingViewModel(service: service)

        await vm.refresh()
        await vm.refresh()

        #expect(vm.track == song)
        #expect(vm.error?.isRetryable == true)
    }

    /// Another device connected Spotify; the token synced here through iCloud Keychain.
    @Test
    func `refresh picks up a connection made on another device`() async {
        let service = ScriptedNowPlayingService(connected: false, results: [.success(song)])
        let vm = NowPlayingViewModel(service: service)
        await vm.refresh()

        service.isConnected = true
        await vm.refresh()

        #expect(vm.isConnected)
        #expect(vm.track == song)
    }

    @Test
    func `disconnecting clears the track`() async {
        let service = ScriptedNowPlayingService(connected: true, results: [.success(song)])
        let vm = NowPlayingViewModel(service: service)
        await vm.refresh()

        await vm.disconnect()

        #expect(!vm.isConnected)
        #expect(vm.track == nil)
    }

    @Test
    func `the refresh loop stops when its task is cancelled`() async throws {
        let service = ScriptedNowPlayingService(connected: true)
        let vm = NowPlayingViewModel(service: service)

        let loop = Task { await vm.run(every: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(100))
        loop.cancel()
        await loop.value
        let countAtCancel = service.fetchCount
        try await Task.sleep(for: .milliseconds(100))

        #expect(countAtCancel >= 2)
        #expect(service.fetchCount == countAtCancel)
    }
}
