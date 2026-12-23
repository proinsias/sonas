import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - TasksCacheOrderTests

/// At launch the panel shows cached tasks until Todoist answers. The cache returns them in no particular
/// order, so each project's tasks must be put back in Todoist's order, or the list reshuffles when live data
/// arrives.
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

    private func task(_ id: String, position: Int) -> TodoTask {
        TodoTask(
            id: id, content: id, description: "", projectID: "home", projectName: "Home",
            due: nil, priority: .normal, isCompleted: false, isCompleting: false, createdAt: nil,
            orderIndex: position
        )
    }

    @Test
    func `given cached tasks saved out of order when the panel starts then each project is in Todoist's order`(
    ) async throws {
        let schema = Schema([CachedWeatherSnapshot.self, CachedLocationSnapshot.self,
                             CachedCalendarEvent.self, CachedTask.self, CachedJamSession.self])
        let cache = try CacheService(container: ModelContainer(
            for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
        try await cache.saveTasks([task("third", position: 2), task("first", position: 0), task("second", position: 1)])
        let vm = TasksViewModel(service: OfflineTaskService(), cache: cache)

        await vm.start()

        #expect(vm.tasksByProject["Home"]?.map(\.id) == ["first", "second", "third"])
        vm.stop()
    }
}
