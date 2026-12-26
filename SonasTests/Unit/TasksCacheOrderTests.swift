import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - TasksCacheOrderTests

/// At launch the panel shows cached tasks until Todoist answers. The cache must give them back in Todoist's
/// order, projects included, or the list reshuffles when live data arrives (and stays wrong offline).
@MainActor
@Suite("Tasks cache order")
struct TasksCacheOrderTests {
    private final class OfflineTaskService: TaskServiceProtocol, @unchecked Sendable {
        /// Not connected, so `start()` shows the cache and fetches nothing.
        let isConnected = false

        func fetchTasks() async throws -> [TodoTask] {
            []
        }

        func fetchProjects() async throws -> [TaskProject] {
            []
        }

        func completeTask(id _: String) async throws {}
        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}
    }

    private func task(_ id: String, project: String, position: Int) -> TodoTask {
        TodoTask(
            id: id, content: id, description: "", projectID: project.lowercased(), projectName: project,
            due: nil, priority: .normal, isCompleted: false, isCompleting: false, createdAt: nil,
            orderIndex: position
        )
    }

    private func makeCache() throws -> CacheService {
        let schema = Schema([CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
                             CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self])
        return try CacheService(container: ModelContainer(
            for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    /// Todoist's order, as `TodoistService.arrange` gives it: School before Home, which is not A to Z.
    private var arranged: [TodoTask] {
        [
            task("s1", project: "School", position: 0), task("s2", project: "School", position: 1),
            task("s3", project: "School", position: 2),
            task("h1", project: "Home", position: 0), task("h2", project: "Home", position: 1)
        ]
    }

    @Test
    func `given tasks saved in Todoist's order when the cache is loaded then that order comes back`() async throws {
        let cache = try makeCache()
        try await cache.saveTasks(arranged)

        let loaded = await cache.loadTasks()

        #expect(loaded.map(\.id) == ["s1", "s2", "s3", "h1", "h2"])
        // Numbered within each project, as the live list is.
        #expect(loaded.map(\.orderIndex) == [0, 1, 2, 0, 1])
    }

    @Test
    func `given cached tasks of two projects when the panel starts then projects keep Todoist's order`(
    ) async throws {
        let cache = try makeCache()
        try await cache.saveTasks(arranged)
        let vm = TasksViewModel(service: OfflineTaskService(), cache: cache)

        await vm.start()

        #expect(vm.orderedProjects == ["School", "Home"])
        #expect(vm.tasksByProject["School"]?.map(\.id) == ["s1", "s2", "s3"])
        #expect(vm.tasksByProject["Home"]?.map(\.id) == ["h1", "h2"])
        vm.stop()
    }
}
