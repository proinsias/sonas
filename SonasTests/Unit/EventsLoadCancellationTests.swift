import Foundation
@testable import Sonas
import Testing

// MARK: - EventsLoadCancellationTests

/// Opening the Mac app must not leave "Calendar Unavailable" behind when the view that asked for the events goes
/// away mid-request, and overlapping loads share one request.
@MainActor
@Suite("Events load cancellation")
struct EventsLoadCancellationTests {
    /// Gives up the way URLSession does when the task asking for the data is cancelled.
    private final class SlowCalendarService: CalendarServiceProtocol, @unchecked Sendable {
        private(set) var fetchCount = 0

        func fetchUpcomingEvents(hours _: Int) async throws -> [CalendarEvent] {
            fetchCount += 1
            await Task.yield()
            try Task.checkCancellation()
            return []
        }

        func connectGoogleAccount() async throws {}
        func disconnectGoogleAccount() async {}
        var isGoogleConnected: Bool {
            false
        }

        var needsGoogleReconnect: Bool {
            false
        }
    }

    private static func model(_ service: SlowCalendarService) -> EventsViewModel {
        EventsViewModel(service: service, cache: CacheService(container: nil))
    }

    @Test
    func `a cancelled caller does not leave an error behind`() async {
        let vm = Self.model(SlowCalendarService())

        let caller = Task { await vm.load() }
        caller.cancel()
        await caller.value

        #expect(vm.error == nil)
        #expect(vm.lastUpdated != nil)
    }

    @Test
    func `overlapping loads share one request`() async {
        let service = SlowCalendarService()
        let vm = Self.model(service)

        async let first: Void = vm.load()
        async let second: Void = vm.load()
        _ = await (first, second)

        #expect(service.fetchCount == 1)
    }
}
