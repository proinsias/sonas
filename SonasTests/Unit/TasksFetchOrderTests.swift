import Foundation
@testable import Sonas
import Testing

// MARK: - TasksFetchOrderTests

/// Settings fetches the tasks again on each project tick, so fetches can overlap. The list on screen must be
/// the newest fetch's, whichever answers last.
@MainActor
@Suite("Tasks fetch order")
struct TasksFetchOrderTests {
    /// The first fetch answers slowly with the old choice; later ones answer at once with the new one.
    private final class SlowFirstService: TaskServiceProtocol, @unchecked Sendable {
        let isConnected = true
        private(set) var fetchCount = 0

        func fetchTasks() async throws -> [TodoTask] {
            fetchCount += 1
            if fetchCount == 1 {
                try? await Task.sleep(for: .milliseconds(200))
                return [Self.task("old")]
            }
            return [Self.task("new")]
        }

        func fetchProjects() async throws -> [TaskProject] {
            []
        }

        func completeTask(id _: String) async throws {}
        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}

        static func task(_ id: String) -> TodoTask {
            TodoTask(
                id: id, content: id, description: "", projectID: "home", projectName: "Home",
                due: nil, priority: .normal, isCompleted: false, isCompleting: false, createdAt: nil,
                orderIndex: 0
            )
        }
    }

    @Test
    func `given a slow fetch in flight when a newer fetch answers first then the newer list stays`() async {
        let service = SlowFirstService()
        let vm = TasksViewModel(service: service, cache: CacheService(container: nil))

        let first = Task { await vm.refresh() }
        // Let the first fetch start and wait on its slow answer.
        while service.fetchCount == 0 {
            await Task.yield()
        }
        await vm.refresh()
        await first.value

        #expect(vm.tasksByProject["Home"]?.map(\.id) == ["new"])
    }
}
