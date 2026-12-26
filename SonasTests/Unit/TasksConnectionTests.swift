import Foundation
@testable import Sonas
import Testing

// MARK: - TasksConnectionTests

/// The Todoist token lives in the iCloud-synced keychain, so another device can connect or disconnect Todoist
/// while this app runs. The Apple TV runs for days: its Tasks tile must follow without a relaunch.
@MainActor
@Suite("Tasks connection on other devices")
struct TasksConnectionTests {
    /// Stands in for the keychain: `isConnected` changes as another device would change it.
    private final class SyncedTaskService: TaskServiceProtocol, @unchecked Sendable {
        var isConnected: Bool
        private(set) var fetchCount = 0

        init(isConnected: Bool) {
            self.isConnected = isConnected
        }

        func fetchTasks() async throws -> [TodoTask] {
            fetchCount += 1
            return TaskServiceMock.fixtures
        }

        func fetchProjects() async throws -> [TaskProject] {
            [TaskProject(id: "p1", name: "Home")]
        }

        func completeTask(id _: String) async throws {}
        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}
    }

    private static func model(_ service: SyncedTaskService) -> TasksViewModel {
        TasksViewModel(service: service, cache: CacheService(container: nil))
    }

    @Test
    func `given a disconnected panel when Todoist is connected on another device then the next refresh shows tasks`(
    ) async {
        let service = SyncedTaskService(isConnected: false)
        let vm = Self.model(service)
        await vm.refresh()
        #expect(!vm.isConnected)
        #expect(service.fetchCount == 0)

        service.isConnected = true
        await vm.refresh()

        #expect(vm.isConnected)
        #expect(service.fetchCount == 1)
        #expect(!vm.tasksByProject.isEmpty)
    }

    @Test
    func `given a connected panel when Todoist is disconnected on another device then the next refresh clears it`(
    ) async {
        let service = SyncedTaskService(isConnected: true)
        let vm = Self.model(service)
        await vm.refresh()
        #expect(!vm.tasksByProject.isEmpty)

        service.isConnected = false
        await vm.refresh()

        #expect(!vm.isConnected)
        #expect(vm.tasksByProject.isEmpty)
        #expect(vm.error == nil)
        #expect(service.fetchCount == 1)
    }
}
