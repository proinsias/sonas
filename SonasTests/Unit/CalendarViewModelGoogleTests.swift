import Foundation
@testable import Sonas
import Testing

// MARK: - CalendarViewModelGoogleTests

/// How the events panel's model handles Google failing, connecting and disconnecting, and calendar changes that
/// arrive while a load is running.
@MainActor
@Suite("Calendar view model and Google")
struct CalendarViewModelGoogleTests {
    /// One load's result: the events returned and what the service then reports about Google.
    private struct Fetch {
        var events: [CalendarEvent]
        var googleFailed = false
        var needsReconnect = false
    }

    /// Plays back one scripted fetch per load.
    private final class ScriptedService: CalendarServiceProtocol, @unchecked Sendable {
        var fetches: [Fetch]
        var connectError: Error?
        /// While set, the first fetch waits until the stream yields.
        var holdFirstFetch: AsyncStream<Void>?
        private(set) var fetchCount = 0
        private(set) var disconnectCount = 0
        private(set) var isGoogleConnected = true
        private(set) var needsGoogleReconnect = false
        private(set) var googleFetchFailed = false

        init(_ fetches: [Fetch]) {
            self.fetches = fetches
        }

        func fetchUpcomingEvents(hours _: Int) async throws -> [CalendarEvent] {
            fetchCount += 1
            if fetchCount == 1, let holdFirstFetch {
                for await _ in holdFirstFetch {
                    break
                }
            }
            let fetch = fetches.isEmpty ? Fetch(events: []) : fetches.removeFirst()
            googleFetchFailed = fetch.googleFailed
            needsGoogleReconnect = fetch.needsReconnect
            return fetch.events
        }

        func connectGoogleAccount() async throws {
            if let connectError { throw connectError }
            isGoogleConnected = true
        }

        func disconnectGoogleAccount() async {
            disconnectCount += 1
            isGoogleConnected = false
        }
    }

    private static func event(_ id: String, hoursFromNow: Double, source: CalendarSource) -> CalendarEvent {
        let start = Date.now.addingTimeInterval(hoursFromNow * 3600)
        return CalendarEvent(
            id: id, title: id, startDate: start, endDate: start.addingTimeInterval(3600), isAllDay: false,
            calendarName: "Home", source: source, attendees: [], calendarColorHex: nil
        )
    }

    private static let dentist = event("dentist", hoursFromNow: 1, source: .iCloud)
    private static let recital = event("recital", hoursFromNow: 2, source: .google)
    private static let swim = event("swim", hoursFromNow: 3, source: .iCloud)

    private static func model(_ service: ScriptedService) -> EventsViewModel {
        EventsViewModel(service: service, cache: CacheService(container: nil))
    }

    /// Waits (briefly) until `condition` holds, for work the model starts in tasks of its own.
    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0 ..< 200 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    // MARK: Google failing

    @Test
    func `given Google fails when the device events load then the earlier Google events stay, marked stale`() async {
        let service = ScriptedService([
            .init(events: [Self.dentist, Self.recital]),
            .init(events: [Self.swim], googleFailed: true)
        ])
        let vm = Self.model(service)
        await vm.load()
        let fetchedAt = vm.lastUpdated

        await vm.refresh()

        #expect(vm.events.map(\.id) == ["recital", "swim"], "Fresh device events, plus Google's from before")
        #expect(vm.liveDataFailed)
        #expect(vm.lastUpdated == fetchedAt)
        #expect(vm.error == nil)
    }

    @Test
    func `given Google needs a reconnect when the device events load then only those show, not stale`() async {
        let service = ScriptedService([
            .init(events: [Self.dentist, Self.recital]),
            .init(events: [Self.swim], googleFailed: true, needsReconnect: true)
        ])
        let vm = Self.model(service)
        await vm.load()

        await vm.refresh()

        #expect(vm.events.map(\.id) == ["swim"])
        #expect(vm.needsGoogleReconnect)
        #expect(!vm.liveDataFailed)
    }

    // MARK: Disconnecting and connecting

    @Test
    func `given iCloud and Google events when Google is disconnected then the iCloud events stay`() async {
        let service = ScriptedService([
            .init(events: [Self.dentist, Self.recital]),
            .init(events: [Self.dentist])
        ])
        let vm = Self.model(service)
        await vm.load()

        await vm.disconnectGoogle()

        #expect(service.disconnectCount == 1)
        #expect(service.fetchCount == 2, "Disconnecting loads again")
        #expect(vm.events == [Self.dentist])
        #expect(!vm.isGoogleConnected)
    }

    @Test
    func `given the user closes Google's sign in page when connecting then no error replaces the events`() async {
        let service = ScriptedService([.init(events: [Self.dentist])])
        let canceled = NSError(domain: "com.google.GIDSignIn", code: -5)
        service.connectError = CalendarServiceError.googleAuthFailed(canceled)
        let vm = Self.model(service)
        await vm.load()

        await vm.reconnectGoogle()

        #expect(vm.error == nil)
        #expect(vm.googleConnectError == nil)
        #expect(vm.events == [Self.dentist])
    }

    @Test
    func `given connecting really fails when connecting then the error is shown`() async {
        let service = ScriptedService([.init(events: [Self.dentist])])
        service.connectError = CalendarServiceError.googleAuthFailed(NSError(domain: "GoogleSignIn", code: -1))
        let vm = Self.model(service)
        await vm.load()

        await vm.reconnectGoogle()

        #expect(vm.error?.title == "Google Connection Failed")
        // Settings shows this one: it doesn't show `error`.
        #expect(vm.googleConnectError != nil)
    }

    // MARK: Calendar changes during a load

    @Test
    func `given a load is running when the calendar changes then a fresh load follows it`() async {
        let (hold, release) = AsyncStream<Void>.makeStream()
        let service = ScriptedService([.init(events: [Self.dentist]), .init(events: [Self.dentist, Self.swim])])
        service.holdFirstFetch = hold
        let vm = Self.model(service)
        let firstLoad = Task { await vm.load() }
        await waitUntil { service.fetchCount == 1 }

        // The first load has already read the calendar; the change must not just join it.
        vm.calendarStoreDidChange(after: .milliseconds(10))
        try? await Task.sleep(for: .milliseconds(100))
        release.yield()
        await firstLoad.value
        await waitUntil { service.fetchCount == 2 && vm.events.count == 2 }

        #expect(service.fetchCount == 2)
        #expect(vm.events == [Self.dentist, Self.swim])
    }
}
