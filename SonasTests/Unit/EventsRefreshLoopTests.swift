import Foundation
@testable import Sonas
import Testing

// MARK: - EventsRefreshLoopTests

@MainActor
@Suite("Events refresh loop")
struct EventsRefreshLoopTests {
    private final class CountingCalendarService: CalendarServiceProtocol, @unchecked Sendable {
        private(set) var fetchCount = 0
        /// Called after each fetch with the running count.
        var onFetch: (@MainActor (Int) -> Void)?

        func fetchUpcomingEvents(hours _: Int) async throws -> [CalendarEvent] {
            fetchCount += 1
            onFetch?(fetchCount)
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

    @Test
    func `the loop fetches again after each interval until cancelled`() async {
        let service = CountingCalendarService()
        let vm = EventsViewModel(service: service, cache: CacheService(container: nil))
        let loop = Task { await vm.run(every: .milliseconds(1)) }
        service.onFetch = { count in
            if count == 3 { loop.cancel() }
        }

        await loop.value

        #expect(service.fetchCount == 3)
    }

    @Test
    func `given a burst of calendar changes when they settle then the events load once`() async throws {
        let service = CountingCalendarService()
        let vm = EventsViewModel(service: service, cache: CacheService(container: nil))

        for _ in 0 ..< 5 {
            vm.calendarStoreDidChange(after: .milliseconds(50))
        }
        try await Task.sleep(for: .milliseconds(400))

        #expect(service.fetchCount == 1)
    }
}
