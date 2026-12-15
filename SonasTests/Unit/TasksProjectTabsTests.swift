import Foundation
@testable import Sonas
import Testing

// MARK: - TasksProjectTabsTests

/// The Tasks panel's project tabs: "All" shows every project, a project tab shows only that project,
/// and a tab whose last task was completed falls back to "All".
@MainActor
@Suite("Tasks project tabs")
struct TasksProjectTabsTests {
    private final class FixedService: TaskServiceProtocol, @unchecked Sendable {
        let isConnected = true
        let tasks: [TodoTask]

        init(tasks: [TodoTask]) {
            self.tasks = tasks
        }

        func fetchTasks() async throws -> [TodoTask] {
            tasks
        }

        func fetchProjects() async throws -> [TaskProject] {
            []
        }

        func completeTask(id _: String) async throws {}
        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}
    }

    private static func task(_ id: String, project: String) -> TodoTask {
        TodoTask(
            id: id, content: "Task \(id)", description: "", projectID: project, projectName: project,
            due: nil, priority: .normal, isCompleted: false, isCompleting: false,
            createdAt: nil, orderIndex: 0
        )
    }

    private static func loadedModel(_ tasks: [TodoTask]) async -> TasksViewModel {
        let vm = TasksViewModel(
            service: FixedService(tasks: tasks),
            cache: CacheService(container: nil),
            undoWindow: .zero
        )
        await vm.start()
        vm.stop()
        return vm
    }

    private static let threeTasksTwoProjects = [
        task("1", project: "Home"),
        task("2", project: "Home"),
        task("3", project: "Admin")
    ]

    @Test
    func `the All tab shows every project`() async {
        let vm = await Self.loadedModel(Self.threeTasksTwoProjects)

        #expect(vm.activeProject == nil)
        #expect(vm.sections().sections.map(\.project) == ["Home", "Admin"])
    }

    @Test
    func `a project tab shows only that project`() async {
        let vm = await Self.loadedModel(Self.threeTasksTwoProjects)

        vm.selectProject("Admin")

        #expect(vm.sections().sections.map(\.project) == ["Admin"])
        #expect(vm.sections().sections.flatMap(\.tasks).map(\.id) == ["3"])
    }

    @Test
    func `the hidden count covers only the active tab`() async {
        let vm = await Self.loadedModel(Self.threeTasksTwoProjects)

        vm.selectProject("Home")
        let shown = vm.sections(limit: 1)

        #expect(shown.sections.flatMap(\.tasks).map(\.id) == ["1"])
        #expect(shown.hidden == 1)
    }

    @Test
    func `a tab falls back to All when its last task is completed`() async {
        let vm = await Self.loadedModel(Self.threeTasksTwoProjects)
        vm.selectProject("Admin")

        await vm.completeTask(Self.task("3", project: "Admin"))

        #expect(vm.activeProject == nil)
        #expect(vm.sections().sections.map(\.project) == ["Home"])
    }

    @Test
    func `tabs are hidden with one project`() async {
        let vm = await Self.loadedModel([Self.task("1", project: "Home")])

        #expect(!vm.showsProjectTabs)
    }

    @Test
    func `tabs show with more than one project`() async {
        let vm = await Self.loadedModel(Self.threeTasksTwoProjects)

        #expect(vm.showsProjectTabs)
    }
}
