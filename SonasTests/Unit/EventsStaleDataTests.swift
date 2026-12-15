import Foundation
@testable import Sonas
import Testing

// MARK: - EventsStaleDataTests

/// A failed refresh keeps the events on screen and flags them as stale, with the time of the last good fetch.
@MainActor
@Suite("Events stale data")
struct EventsStaleDataTests {
    private final class ScriptedCalendarService: CalendarServiceProtocol, @unchecked Sendable {
        var results: [Result<[CalendarEvent], Error>]

        init(_ results: [Result<[CalendarEvent], Error>]) {
            self.results = results
        }

        func fetchUpcomingEvents(hours _: Int) async throws -> [CalendarEvent] {
            try results.removeFirst().get()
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

    private static let standup = CalendarEvent(
        id: "e1", title: "Standup", startDate: .distantFuture, endDate: .distantFuture, isAllDay: false,
        calendarName: "Work", source: .iCloud, attendees: [], calendarColorHex: nil
    )

    private static func model(_ results: [Result<[CalendarEvent], Error>]) -> EventsViewModel {
        EventsViewModel(service: ScriptedCalendarService(results), cache: CacheService(container: nil))
    }

    private struct Offline: Error {}

    @Test
    func `a failed refresh keeps the events and marks them stale`() async {
        let vm = Self.model([.success([Self.standup]), .failure(Offline())])
        await vm.load()
        let fetchedAt = vm.lastUpdated

        await vm.refresh()

        #expect(vm.events == [Self.standup])
        #expect(vm.error == nil)
        #expect(vm.liveDataFailed)
        #expect(vm.lastUpdated == fetchedAt)
        #expect(fetchedAt != nil)
    }

    @Test
    func `a later good refresh clears the stale flag`() async {
        let vm = Self.model([.success([Self.standup]), .failure(Offline()), .success([Self.standup])])
        await vm.load()
        await vm.refresh()

        await vm.refresh()

        #expect(!vm.liveDataFailed)
    }

    @Test
    func `a failed first load shows the error, not a stale badge`() async {
        let vm = Self.model([.failure(Offline())])

        await vm.load()

        #expect(vm.error?.title == "Calendar Unavailable")
        #expect(!vm.liveDataFailed)
    }
}
