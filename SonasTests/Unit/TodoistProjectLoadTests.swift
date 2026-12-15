import Foundation
@testable import Sonas
import Testing

// MARK: - TodoistProjectLoadTests

/// The Settings project list: opening Settings must not leave "Could not load projects" behind when the
/// view's own task is cancelled, and overlapping requests share one load.
@MainActor
@Suite("Todoist project loading")
struct TodoistProjectLoadTests {
    /// Gives up the way URLSession does when the task asking for the data is cancelled.
    private final class SlowProjectService: TaskServiceProtocol, @unchecked Sendable {
        let isConnected = true
        private(set) var fetchProjectsCount = 0

        func fetchProjects() async throws -> [TaskProject] {
            fetchProjectsCount += 1
            await Task.yield()
            try Task.checkCancellation()
            return [TaskProject(id: "p1", name: "Home")]
        }

        func fetchTasks() async throws -> [TodoTask] {
            []
        }

        func completeTask(id _: String) async throws {}
        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}
    }

    private static func model(_ service: SlowProjectService) -> TasksViewModel {
        TasksViewModel(service: service, cache: CacheService(container: nil))
    }

    @Test
    func `a cancelled caller does not leave the project list failed`() async {
        let vm = Self.model(SlowProjectService())

        let caller = Task { await vm.reloadProjects() }
        caller.cancel()
        await caller.value

        #expect(!vm.projectsLoadFailed)
        #expect(vm.availableProjects.map(\.name) == ["Home"])
    }

    @Test
    func `overlapping project loads share one request`() async {
        let service = SlowProjectService()
        let vm = Self.model(service)

        async let first: Void = vm.reloadProjects()
        async let second: Void = vm.reloadProjects()
        _ = await (first, second)

        #expect(service.fetchProjectsCount == 1)
        #expect(vm.availableProjects.count == 1)
    }
}
