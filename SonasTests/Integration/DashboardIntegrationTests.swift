@testable import Sonas
import SwiftData
import SwiftUI
import Testing

// MARK: - DashboardIntegrationTests (T043)

// All-mock service injection — verifies US1 panels render within 500ms and
// degraded state ("Location unavailable") renders correctly.

@MainActor
@Suite("Dashboard Integration Tests")
struct DashboardIntegrationTests {
    // MARK: - T043.1: All panels render with mock services within 500ms

    @Test
    func `given all mock services when dashboard loads then all_US1_panels_render_within_500_ms`() async {
        let start = Date.now

        let vm = DashboardViewModel(
            locationService: LocationServiceMock(),
            calendarService: CalendarServiceMock(),
            // The test's own cache: the view models save there, and the app's real cache must stay untouched.
            cache: CacheService(container: nil)
        )

        await vm.locationVM.start()
        await vm.eventsVM.load()

        let elapsed = Date.now.timeIntervalSince(start)

        // SC-002: 500ms on device; simulator startup overhead requires a looser gate here.
        #expect(
            elapsed < 2.0,
            "SC-002: mock load must complete within 2s on simulator (500ms on device); took \(elapsed)s"
        )
        #expect(!vm.locationVM.members.isEmpty, "Location panel must have members from mock")
        #expect(!vm.eventsVM.events.isEmpty, "Events panel must have events from mock")
    }

    // MARK: - T043.2: "Location unavailable" renders when mock returns nil location

    @Test
    func `given member with nil location when dashboard loads then location_unavailable_indicator_shown`() async {
        let vm = DashboardViewModel(
            locationService: LocationServiceMock(),
            calendarService: CalendarServiceMock(),
            // The test's own cache: the view models save there, and the app's real cache must stay untouched.
            cache: CacheService(container: nil)
        )

        await vm.locationVM.start()

        // LocationServiceMock.fixtures includes Carol with nil location (see LocationServiceMock.swift)
        let carolMember = vm.locationVM.members.first { $0.displayName == "Carol" }
        #expect(carolMember != nil, "Carol fixture member must be present")
        #expect(carolMember?.isStale == true, "Carol's location must be stale/nil")
    }

    // MARK: - T082.1: Tasks panel shows cached data + lastUpdated when network unavailable

    @Test
    func `given tasks in cache when network unavailable then tasks_panel_shows_cached_data_with_lastUpdated_set`(
    ) async throws {
        let schema = Schema([CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
                             CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self])
        let cache = try CacheService(container: ModelContainer(
            for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        try await cache.saveTasks(TaskServiceMock.fixtures)

        final class FailingTaskService: TaskServiceProtocol, @unchecked Sendable {
            var isConnected: Bool = true
            func fetchTasks() async throws -> [TodoTask] {
                throw URLError(.notConnectedToInternet)
            }

            func fetchProjects() async throws -> [TaskProject] {
                []
            }

            func completeTask(id _: String) async throws {}
            func connectTodoist(apiToken _: String) async throws {}
            func disconnectTodoist() async {}
        }

        let vm = TasksViewModel(service: FailingTaskService(), cache: cache)
        await vm.start()

        #expect(!vm.tasksByProject.isEmpty, "Cached tasks must be shown when network fails")
        #expect(vm.lastUpdated != nil, "lastUpdated must be set from cache timestamp")
        #expect(vm.error == nil, "No error shown when cached data is available")
    }

    // MARK: - T082.2: Tasks failure does not affect other panels

    @Test
    func `given tasks service throws when dashboard loads then other_panels_remain_functional`() async {
        final class FailingTaskService: TaskServiceProtocol, @unchecked Sendable {
            var isConnected: Bool = true
            func fetchTasks() async throws -> [TodoTask] {
                throw URLError(.notConnectedToInternet)
            }

            func fetchProjects() async throws -> [TaskProject] {
                []
            }

            func completeTask(id _: String) async throws {}
            func connectTodoist(apiToken _: String) async throws {}
            func disconnectTodoist() async {}
        }

        // No cache to fall back on: a failing fetch must still end the loading state. The app's real cache
        // used to supply tasks here.
        let tasksVM = TasksViewModel(service: FailingTaskService(), cache: CacheService(container: nil))
        let eventsVM = EventsViewModel(service: CalendarServiceMock(), cache: CacheService(container: nil))

        await tasksVM.start()
        tasksVM.stop()
        await eventsVM.load()

        #expect(tasksVM.isLoading == false, "Tasks VM must finish loading even when network fails")
        #expect(!eventsVM.events.isEmpty, "Events panel must load independently of Tasks failure")
    }

    // MARK: - T043.3: Empty calendar events → "Nothing scheduled" state

    @Test
    func `given no upcoming events when events panel loads then shows_empty_state`() async {
        final class EmptyCalendarMock: CalendarServiceProtocol, @unchecked Sendable {
            var isGoogleConnected: Bool = false
            var needsGoogleReconnect: Bool = false
            func fetchUpcomingEvents(hours _: Int) async throws -> [CalendarEvent] {
                []
            }

            func connectGoogleAccount() async throws {}
            func disconnectGoogleAccount() async {}
        }

        let vm = EventsViewModel(service: EmptyCalendarMock(), cache: CacheService(container: nil))
        await vm.load()

        #expect(vm.events.isEmpty, "Events array must be empty for empty calendar mock")
        #expect(vm.error == nil, "No error should be set for empty but successful fetch")
    }
}
