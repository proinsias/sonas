import Foundation
@testable import Sonas
import Testing

// MARK: - TVShellCalendarTests

/// The Apple TV's calendar: when the refresh loop fetches it, and what a failed fetch leaves on screen.
@MainActor
@Suite("Apple TV calendar refresh")
struct TVShellCalendarTests {
    private static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private static let dinner = CalendarEvent(
        id: "tv-e1", title: "Family Dinner", startDate: .distantFuture, endDate: .distantFuture, isAllDay: false,
        calendarName: "Family", source: .google, attendees: [], calendarColorHex: nil
    )

    /// What one calendar fetch does.
    private enum Outcome {
        case events([CalendarEvent])
        /// A network failure: the account is still connected.
        case offline
        /// Disconnected on the iPhone, or the grant was revoked.
        case signedOut
    }

    /// Plays back one outcome per fetch, setting `needsReauth` the way TVCalendarService does.
    @MainActor
    private final class ScriptedTVCalendarService: TVCalendarServiceProtocol {
        private var outcomes: [Outcome]
        private(set) var needsReauth = false

        var isGoogleConnected: Bool {
            !needsReauth
        }

        init(_ outcomes: [Outcome]) {
            self.outcomes = outcomes
        }

        func fetchUpcomingEvents(hours _: Int) async throws -> [CalendarEvent] {
            switch outcomes.removeFirst() {
            case let .events(events):
                needsReauth = false
                return events
            case .offline:
                needsReauth = false
                throw CalendarServiceError.fetchFailed(URLError(.notConnectedToInternet))
            case .signedOut:
                needsReauth = true
                throw CalendarServiceError.googleAuthFailed(URLError(.userAuthenticationRequired))
            }
        }
    }

    /// Fails each fetch with the next error in the list.
    private final class FailingCalendarClient: TVCalendarClientProtocol, @unchecked Sendable {
        private let lock = NSLock()
        private var errors: [Error]

        init(_ errors: [Error]) {
            self.errors = errors
        }

        func fetchEvents(from _: Date, to _: Date) async throws -> [CalendarEvent] {
            throw lock.withLock { errors.removeFirst() }
        }
    }

    private static func shell(_ outcomes: [Outcome]) -> TVShell {
        let cache = CacheService(container: nil)
        return TVShell(
            calendarService: ScriptedTVCalendarService(outcomes),
            nowPlayingVM: NowPlayingViewModel(service: NowPlayingServiceMock(), jamLinks: InMemoryJamLinkStore()),
            weatherVM: WeatherViewModel(service: WeatherServiceMock(), cache: cache),
            locationVM: LocationViewModel(service: LocationServiceMock(), onArrival: nil, cache: cache),
            photoVM: PhotoViewModel(service: PhotoServiceMock()),
            tasksVM: TasksViewModel(service: TaskServiceMock(), cache: cache)
        )
    }

    // MARK: Refresh cadence

    @Test
    func `given the calendar never loaded when the loop ticks then it fetches`() {
        #expect(TVShell.isCalendarDue(lastUpdated: nil, now: Self.now))
    }

    @Test
    func `given the calendar loaded a minute ago when the loop ticks then it waits`() {
        let lastUpdated = Self.now.addingTimeInterval(-60)
        #expect(!TVShell.isCalendarDue(lastUpdated: lastUpdated, now: Self.now))
    }

    @Test
    func `given the calendar loaded five minutes ago when the loop ticks then it fetches`() {
        let lastUpdated = Self.now.addingTimeInterval(-TVShell.calendarRefreshInterval)
        #expect(TVShell.isCalendarDue(lastUpdated: lastUpdated, now: Self.now))
    }

    @Test
    func `given the apple tv slept overnight when the first tick runs then the calendar is fetched`() {
        // Ticks count minutes awake, not minutes passed: a tick counter could leave last night's list up.
        let lastUpdated = Self.now.addingTimeInterval(-8 * 3600)
        #expect(TVShell.isCalendarDue(lastUpdated: lastUpdated, now: Self.now))
    }

    // MARK: Failures

    @Test
    func `given events on screen when google calendar is disconnected then the events are cleared`() async {
        let shell = Self.shell([.events([Self.dinner]), .signedOut])
        await shell.refreshCalendar()
        await shell.refreshCalendar()

        // The Top Shelf is written from this list, so it must not keep the old account's events either.
        #expect(shell.calendarEvents.isEmpty)
        #expect(shell.calendarNeedsAuth)
        #expect(!shell.calendarFetchFailed)
    }

    @Test
    func `given events on screen when a fetch fails offline then the events stay and are marked failed`() async {
        let shell = Self.shell([.events([Self.dinner]), .offline])
        await shell.refreshCalendar()
        await shell.refreshCalendar()

        #expect(shell.calendarEvents == [Self.dinner])
        #expect(shell.calendarFetchFailed)
        #expect(!shell.calendarNeedsAuth)
        #expect(shell.calendarLastUpdated != nil)
    }

    @Test
    func `given no network at boot when the first fetch fails then the calendar is marked failed`() async {
        let shell = Self.shell([.offline])
        await shell.refreshCalendar()

        // The tile shows "Calendar unavailable" for this state, not "Nothing scheduled".
        #expect(shell.calendarEvents.isEmpty)
        #expect(shell.calendarFetchFailed)
        #expect(!shell.isCalendarLoading)
        #expect(shell.calendarLastUpdated == nil)
    }

    @Test
    func `given a revoked grant when a later fetch fails offline then reconnecting is no longer asked for`() async {
        let client = FailingCalendarClient([
            CalendarServiceError.googleAuthFailed(URLError(.userAuthenticationRequired)),
            CalendarServiceError.fetchFailed(URLError(.notConnectedToInternet))
        ])
        let service = TVCalendarService(client: client, isConnected: true)

        _ = try? await service.fetchUpcomingEvents(hours: 48)
        #expect(service.needsReauth)

        _ = try? await service.fetchUpcomingEvents(hours: 48)
        #expect(!service.needsReauth)
    }
}
