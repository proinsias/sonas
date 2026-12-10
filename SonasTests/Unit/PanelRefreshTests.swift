import CoreGraphics
import Foundation
@testable import Sonas
import Testing

// MARK: - PanelRefreshTests

/// Refreshing, or coming back to a panel, must keep its content on screen. Only the first load may
/// set `isLoading`, because the panels show a grey skeleton whenever it is true.
@MainActor
@Suite("Panel refresh keeps content")
struct PanelRefreshTests {
    // MARK: Fakes

    /// Lets a test hold one call inside a service and look at the view model meanwhile.
    private final class Gate: @unchecked Sendable {
        private let started: AsyncStream<Void>
        private let startedSignal: AsyncStream<Void>.Continuation
        private let released: AsyncStream<Void>
        private let releaseSignal: AsyncStream<Void>.Continuation

        init() {
            (started, startedSignal) = AsyncStream.makeStream(of: Void.self)
            (released, releaseSignal) = AsyncStream.makeStream(of: Void.self)
        }

        /// Called by the service: reports that it was reached, then waits for `open()`.
        func pass() async {
            startedSignal.yield()
            for await _ in released {
                return
            }
        }

        func waitUntilReached() async {
            for await _ in started {
                return
            }
        }

        func open() {
            releaseSignal.yield()
        }
    }

    private final class GatedCalendarService: CalendarServiceProtocol, @unchecked Sendable {
        private let inner = CalendarServiceMock()
        let gate = Gate()
        var holdNextFetch = false
        let isGoogleConnected = false
        let needsGoogleReconnect = false

        func fetchUpcomingEvents(hours: Int) async throws -> [CalendarEvent] {
            if holdNextFetch { await gate.pass() }
            return try await inner.fetchUpcomingEvents(hours: hours)
        }

        func connectGoogleAccount() async throws {}
        func disconnectGoogleAccount() async {}
    }

    private final class GatedPhotoService: PhotoServiceProtocol, @unchecked Sendable {
        private let inner = PhotoServiceMock()
        let gate = Gate()
        var holdNextFetch = false
        var selectedAlbumName: String? {
            inner.selectedAlbumName
        }

        func fetchRecentPhotos(limit: Int) async throws -> [Photo] {
            if holdNextFetch { await gate.pass() }
            return try await inner.fetchRecentPhotos(limit: limit)
        }

        func loadThumbnail(for photo: Photo, size: CGSize) async throws -> Data {
            try await inner.loadThumbnail(for: photo, size: size)
        }

        func loadFullImage(for photo: Photo) async throws -> Data {
            try await inner.loadFullImage(for: photo)
        }

        func selectSharedAlbum() async throws -> String {
            try await inner.selectSharedAlbum()
        }
    }

    /// Opens a new stream on every `startPublishing()`. The first one delivers a member at once;
    /// later ones stay silent until the test calls `deliver(_:)`, and report that they were reached.
    private final class StubLocationService: LocationServiceProtocol, @unchecked Sendable {
        let gate = Gate()
        private(set) var familyLocations = AsyncStream<[FamilyMember]> { $0.finish() }
        private var continuation: AsyncStream<[FamilyMember]>.Continuation?
        private var startCount = 0
        let unavailableReason: LocationServiceError? = nil

        func startPublishing() async {
            let (stream, continuation) = AsyncStream.makeStream(of: [FamilyMember].self)
            familyLocations = stream
            self.continuation = continuation
            startCount += 1
            if startCount == 1 {
                continuation.yield([Self.alice])
            } else {
                await gate.pass()
            }
        }

        func deliver(_ members: [FamilyMember]) {
            continuation?.yield(members)
        }

        func stopPublishing() async {
            continuation?.finish()
        }

        func refresh() async throws -> [FamilyMember] {
            []
        }

        static let alice = FamilyMember(id: "alice", displayName: "Alice", location: nil)
    }

    // MARK: Events

    @Test
    func `given events on screen when they refresh then the skeleton does not come back`() async {
        let service = GatedCalendarService()
        let viewModel = EventsViewModel(service: service)
        await viewModel.load()
        #expect(viewModel.isLoading == false)
        let shown = viewModel.events

        service.holdNextFetch = true
        let refresh = Task { await viewModel.refresh() }
        await service.gate.waitUntilReached()

        #expect(viewModel.isLoading == false)
        #expect(viewModel.events == shown)
        service.gate.open()
        await refresh.value
    }

    @Test
    func `given a first load in progress then the events panel shows its skeleton`() async {
        let service = GatedCalendarService()
        service.holdNextFetch = true
        let viewModel = EventsViewModel(service: service)

        let firstLoad = Task { await viewModel.load() }
        await service.gate.waitUntilReached()

        #expect(viewModel.isLoading)
        service.gate.open()
        await firstLoad.value
        #expect(viewModel.isLoading == false)
    }

    // MARK: Photos

    @Test
    func `given photos on screen when they reload then the skeleton does not come back`() async {
        let service = GatedPhotoService()
        let viewModel = PhotoViewModel(service: service)
        await viewModel.load()
        #expect(viewModel.isLoading == false)
        let shown = viewModel.photos

        service.holdNextFetch = true
        let reload = Task { await viewModel.reload() }
        await service.gate.waitUntilReached()

        #expect(viewModel.isLoading == false)
        #expect(viewModel.photos == shown)
        service.gate.open()
        await reload.value
    }

    @Test
    func `given a first load in progress then the photos panel shows its skeleton`() async {
        let service = GatedPhotoService()
        service.holdNextFetch = true
        let viewModel = PhotoViewModel(service: service)

        let firstLoad = Task { await viewModel.load() }
        await service.gate.waitUntilReached()

        #expect(viewModel.isLoading)
        service.gate.open()
        await firstLoad.value
        #expect(viewModel.isLoading == false)
    }

    // MARK: Family

    @Test
    func `given members on screen when the panel starts again then the skeleton does not come back`() async {
        let service = StubLocationService()
        let viewModel = LocationViewModel(service: service, onArrival: nil)
        await viewModel.start()
        #expect(viewModel.members == [StubLocationService.alice])
        #expect(viewModel.isLoading == false)

        let restart = Task { await viewModel.start() }
        await service.gate.waitUntilReached()

        #expect(viewModel.isLoading == false)
        #expect(viewModel.members == [StubLocationService.alice])
        service.deliver([StubLocationService.alice])
        service.gate.open()
        await restart.value
        await viewModel.stop()
    }
}
