import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - TasksStaleBadgeTests

/// `liveDataFailed` drives the Tasks card's offline badge (`staleDataBadge`). The badge must show
/// only when cached tasks are on screen because the live fetch failed, never on fresh data.
@MainActor
@Suite("Tasks stale-data badge")
struct TasksStaleBadgeTests {
    private final class StubTaskService: TaskServiceProtocol, @unchecked Sendable {
        let isConnected = true
        let failure: Error?

        init(failure: Error?) {
            self.failure = failure
        }

        func fetchTasks() async throws -> [TodoTask] {
            if let failure { throw failure }
            return TaskServiceMock.fixtures
        }

        func fetchProjects() async throws -> [TaskProject] {
            []
        }

        func completeTask(id _: String) async throws {}
        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}
    }

    private static func inMemoryCache() throws -> CacheService {
        let schema = Schema([CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
                             CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self])
        return try CacheService(container: ModelContainer(
            for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    @Test
    func `given live fetch succeeds when tasks load then no offline badge`() async throws {
        let vm = try TasksViewModel(service: StubTaskService(failure: nil), cache: Self.inMemoryCache())

        await vm.start()
        vm.stop()

        #expect(!vm.tasksByProject.isEmpty)
        #expect(vm.liveDataFailed == false)
    }

    @Test
    func `given cached tasks when live fetch fails then offline badge shows`() async throws {
        let cache = try Self.inMemoryCache()
        try await cache.saveTasks(TaskServiceMock.fixtures)
        let vm = TasksViewModel(
            service: StubTaskService(failure: URLError(.notConnectedToInternet)),
            cache: cache
        )

        await vm.start()
        vm.stop()

        #expect(!vm.tasksByProject.isEmpty)
        #expect(vm.liveDataFailed == true)
    }
}
