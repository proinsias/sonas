import Foundation
@testable import Sonas
import Testing

// MARK: - TasksCompletionTests

/// Completing a task: the project header goes with its last task, Todoist is told only after the undo
/// window, and projects keep Todoist's order.
@MainActor
@Suite("Tasks completion, undo and order")
struct TasksCompletionTests {
    private final class SpyService: TaskServiceProtocol, @unchecked Sendable {
        let isConnected = true
        var tasks: [TodoTask]
        var shouldFail = false
        private(set) var completedIDs: [String] = []

        init(tasks: [TodoTask]) {
            self.tasks = tasks
        }

        func fetchTasks() async throws -> [TodoTask] {
            tasks
        }

        func fetchProjects() async throws -> [TaskProject] {
            []
        }

        func completeTask(id: String) async throws {
            if shouldFail { throw TaskServiceError.networkError(NSError(domain: "test", code: -1)) }
            completedIDs.append(id)
        }

        func connectTodoist(apiToken _: String) async throws {}
        func disconnectTodoist() async {}
    }

    private static func task(_ id: String, project: String, order: Int = 0) -> TodoTask {
        TodoTask(
            id: id, content: "Task \(id)", description: "", projectID: project, projectName: project,
            due: nil, priority: .normal, isCompleted: false, isCompleting: false,
            createdAt: nil, orderIndex: order
        )
    }

    private static func loadedModel(
        _ tasks: [TodoTask],
        undoWindow: Duration = .zero
    ) async -> (TasksViewModel, SpyService) {
        let service = SpyService(tasks: tasks)
        let vm = TasksViewModel(service: service, cache: CacheService(container: nil), undoWindow: undoWindow)
        await vm.start()
        vm.stop()
        return (vm, service)
    }

    // MARK: Empty projects

    @Test
    func `completing the last task in a project removes the project`() async {
        let (vm, _) = await Self.loadedModel([Self.task("a", project: "Home"), Self.task("b", project: "Admin")])

        await vm.completeTask(Self.task("a", project: "Home"))

        #expect(vm.tasksByProject.keys.sorted() == ["Admin"])
        #expect(vm.orderedProjects == ["Admin"])
    }

    @Test
    func `completing every task leaves nothing to show`() async {
        let (vm, _) = await Self.loadedModel([Self.task("a", project: "Home")])

        await vm.completeTask(Self.task("a", project: "Home"))

        #expect(vm.tasksByProject.isEmpty)
    }

    @Test
    func `a failed completion brings back a project that had been removed`() async {
        let (vm, service) = await Self.loadedModel([Self.task("a", project: "Home")])
        service.shouldFail = true

        await vm.completeTask(Self.task("a", project: "Home"))

        #expect(vm.tasksByProject["Home"]?.map(\.id) == ["a"])
        #expect(vm.orderedProjects == ["Home"])
        #expect(vm.completionErrorToast != nil)
    }

    // MARK: Undo

    @Test
    func `undo inside the window restores the task and never calls Todoist`() async {
        let (vm, service) = await Self.loadedModel([Self.task("a", project: "Home")], undoWindow: .milliseconds(300))

        let completing = Task { await vm.completeTask(Self.task("a", project: "Home")) }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(vm.pendingUndo?.id == "a")
        #expect(vm.tasksByProject.isEmpty)

        vm.undoCompletion()
        await completing.value

        #expect(vm.pendingUndo == nil)
        #expect(vm.tasksByProject["Home"]?.map(\.id) == ["a"])
        #expect(service.completedIDs.isEmpty)
    }

    @Test
    func `without undo Todoist is told once the window closes`() async {
        let (vm, service) = await Self.loadedModel([Self.task("a", project: "Home")], undoWindow: .milliseconds(50))

        await vm.completeTask(Self.task("a", project: "Home"))

        #expect(service.completedIDs == ["a"])
        #expect(vm.pendingUndo == nil)
    }

    @Test
    func `completing a second task sends the first straight away`() async {
        let tasks = [Self.task("a", project: "Home"), Self.task("b", project: "Home", order: 1)]
        let (vm, service) = await Self.loadedModel(tasks, undoWindow: .milliseconds(400))

        let first = Task { await vm.completeTask(tasks[0]) }
        try? await Task.sleep(for: .milliseconds(50))
        let second = Task { await vm.completeTask(tasks[1]) }
        try? await Task.sleep(for: .milliseconds(50))

        #expect(service.completedIDs == ["a"])
        #expect(vm.pendingUndo?.id == "b")
        vm.undoCompletion()
        await first.value
        await second.value
        #expect(service.completedIDs == ["a"])
        #expect(vm.tasksByProject["Home"]?.map(\.id) == ["b"])
    }

    @Test
    func `flushing sends a waiting completion at once and leaves nothing to undo`() async {
        let (vm, service) = await Self.loadedModel([Self.task("a", project: "Home")], undoWindow: .seconds(30))

        let completing = Task { await vm.completeTask(Self.task("a", project: "Home")) }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(service.completedIDs.isEmpty)

        await vm.flushPendingCompletion()
        vm.undoCompletion()

        #expect(service.completedIDs == ["a"])
        #expect(vm.pendingUndo == nil)
        #expect(vm.tasksByProject.isEmpty)
        completing.cancel()
    }

    @Test
    func `flushing with nothing waiting does nothing`() async {
        let (vm, service) = await Self.loadedModel([Self.task("a", project: "Home")])

        await vm.flushPendingCompletion()

        #expect(service.completedIDs.isEmpty)
        #expect(vm.tasksByProject["Home"]?.map(\.id) == ["a"])
    }

    @Test
    func `a refresh during the window does not bring the task back`() async {
        let (vm, service) = await Self.loadedModel(
            [Self.task("a", project: "Home"), Self.task("b", project: "Admin")],
            undoWindow: .milliseconds(300)
        )

        let completing = Task { await vm.completeTask(Self.task("a", project: "Home")) }
        try? await Task.sleep(for: .milliseconds(50))
        await vm.refresh()

        #expect(vm.tasksByProject.keys.sorted() == ["Admin"])
        vm.undoCompletion()
        await completing.value
        #expect(service.completedIDs.isEmpty)
    }

    // MARK: Order and compact list

    @Test
    func `projects keep the order the service returned them in`() async {
        let tasks = [Self.task("z", project: "Zoo"), Self.task("a", project: "Admin"), Self.task("m", project: "Home")]
        let (vm, _) = await Self.loadedModel(tasks)

        #expect(vm.orderedProjects == ["Zoo", "Admin", "Home"])
    }

    @Test
    func `the compact list caps tasks and counts what is hidden`() async {
        let tasks = [
            Self.task("a", project: "Home", order: 0), Self.task("b", project: "Home", order: 1),
            Self.task("c", project: "Home", order: 2), Self.task("d", project: "Admin", order: 0),
            Self.task("e", project: "Admin", order: 1)
        ]
        let (vm, _) = await Self.loadedModel(tasks)

        let capped = vm.sections(limit: 4)
        #expect(capped.sections.map(\.project) == ["Home", "Admin"])
        #expect(capped.sections.map { $0.tasks.map(\.id) } == [["a", "b", "c"], ["d"]])
        #expect(capped.hidden == 1)

        let all = vm.sections()
        #expect(all.hidden == 0)
        #expect(all.sections.flatMap(\.tasks).count == 5)
    }

    @Test
    func `a project with no room left under the cap gets no header`() async {
        let tasks = [Self.task("a", project: "Home"), Self.task("b", project: "Admin")]
        let (vm, _) = await Self.loadedModel(tasks)

        let capped = vm.sections(limit: 1)

        #expect(capped.sections.map(\.project) == ["Home"])
        #expect(capped.hidden == 1)
    }

    // MARK: Overdue

    @Test(arguments: [
        (-1, true), (-30, true), (0, false), (1, false)
    ])
    func `a due date is overdue only when its day has passed`(daysFromNow: Int, expected: Bool) {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12)) ?? .now
        let date = calendar.date(byAdding: .day, value: daysFromNow, to: now)

        let due = TaskDue(date: date, string: "x", isRecurring: false)

        #expect(due.isOverdue(now: now, calendar: calendar) == expected)
    }

    @Test
    func `a due string with no date is never overdue`() {
        #expect(!TaskDue(date: nil, string: "every Monday", isRecurring: true).isOverdue())
    }
}
