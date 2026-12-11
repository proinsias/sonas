import Foundation
import Observation

// MARK: - TasksViewModel (T057)

@Observable
@MainActor
final class TasksViewModel {
    // MARK: Published state

    private(set) var tasksByProject: [String: [TodoTask]] = [:]
    /// Project names in Todoist's order. The service returns tasks project by project in that order.
    private(set) var projectOrder: [String] = []
    /// The task just completed, kept off the list until the undo window closes. Todoist hears about
    /// it only then.
    private(set) var pendingUndo: TodoTask?
    private(set) var isLoading: Bool = true
    private(set) var error: PanelError?
    private(set) var completionErrorToast: String?
    private(set) var lastUpdated: Date?
    /// True while cached tasks are shown because the last live fetch failed (drives the
    /// panel's offline badge). Mirrors `WeatherViewModel.liveDataFailed`.
    private(set) var liveDataFailed: Bool = false

    // MARK: Dependencies

    private let service: any TaskServiceProtocol
    private let cache: CacheServiceProtocol
    private var refreshTimer: Timer?
    private let refreshInterval: TimeInterval
    private let undoWindow: Duration
    private var pendingToken = 0

    private(set) var isConnected: Bool
    private(set) var availableProjects: [TaskProject] = []
    private(set) var isLoadingProjects: Bool = false
    private(set) var projectsLoadFailed: Bool = false

    init(
        service: any TaskServiceProtocol,
        cache: CacheServiceProtocol? = nil,
        refreshInterval: TimeInterval = 5 * 60,
        undoWindow: Duration = .seconds(5),
    ) {
        self.service = service
        self.cache = cache ?? CacheService.shared
        self.refreshInterval = refreshInterval
        self.undoWindow = undoWindow
        isConnected = service.isConnected
    }

    static func makeDefault() -> TasksViewModel {
        let useMock = ProcessInfo.processInfo.environment["USE_MOCK_TASKS"] == "1"
        return TasksViewModel(service: useMock ? TaskServiceMock() : TodoistService())
    }

    // MARK: - Data loading

    func start() async {
        if isConnected, availableProjects.isEmpty, !projectsLoadFailed {
            await loadProjects()
        }
        // Load cached tasks first
        let cached = await cache.loadTasks()
        if !cached.isEmpty {
            setTasks(cached.sorted { $0.projectName < $1.projectName })
            lastUpdated = await cache.loadTasksSavedAt()
            isLoading = false
        }
        await fetchLive()
        startRefreshTimer()
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    func refresh() async {
        await fetchLive()
    }

    // MARK: - Todoist connection (called from SettingsView)

    func connectTodoist(apiToken: String) async throws {
        try await service.connectTodoist(apiToken: apiToken)
        isConnected = true
        await loadProjects()
        await start()
    }

    func disconnectTodoist() async {
        await service.disconnectTodoist()
        isConnected = false
        availableProjects = []
        isLoadingProjects = false
        projectsLoadFailed = false
        setTasks([])
        pendingUndo = nil
        error = nil
        liveDataFailed = false
        isLoading = false
    }

    func reloadProjects() async {
        await loadProjects()
    }

    // MARK: - Task completion with undo

    /// Takes the task off the list, then completes it in Todoist once the undo window has passed.
    /// `undoCompletion()` inside the window puts it back and nothing is sent.
    func completeTask(_ task: TodoTask) async {
        await flushPendingCompletion()
        removeFromList(task)
        pendingToken += 1
        let token = pendingToken
        pendingUndo = task

        try? await Task.sleep(for: undoWindow)
        guard pendingToken == token, let pending = pendingUndo else { return }
        pendingUndo = nil
        await sendCompletion(pending)
    }

    func undoCompletion() {
        guard let task = pendingUndo else { return }
        pendingUndo = nil
        pendingToken += 1
        restore(task)
    }

    /// Sends a completion that is still inside its undo window now. Called when the app leaves the
    /// foreground, so a task the user finished is not lost if the app is then closed.
    func flushPendingCompletion() async {
        guard let pending = pendingUndo else { return }
        pendingUndo = nil
        pendingToken += 1
        await sendCompletion(pending)
    }

    private func sendCompletion(_ task: TodoTask) async {
        do {
            try await service.completeTask(id: task.id)
            try? await cache.saveTasks(orderedTasks)
        } catch {
            restore(task)
            completionErrorToast = "Couldn't complete task. Please try again."
            SonasLogger.error(SonasLogger.tasks, "TasksViewModel: completeTask failed", error: error)
        }
    }

    private func removeFromList(_ task: TodoTask) {
        var updated = tasksByProject
        updated[task.projectName] = updated[task.projectName]?.filter { $0.id != task.id }
        if updated[task.projectName]?.isEmpty == true {
            updated[task.projectName] = nil
        }
        tasksByProject = updated
    }

    private func restore(_ task: TodoTask) {
        var updated = tasksByProject
        updated[task.projectName] = ((updated[task.projectName] ?? []) + [task])
            .sorted { $0.orderIndex < $1.orderIndex }
        tasksByProject = updated
        if !projectOrder.contains(task.projectName) { projectOrder.append(task.projectName) }
    }

    func dismissToast() {
        completionErrorToast = nil
    }

    // MARK: - Display

    /// Project names that have tasks, in Todoist's order.
    var orderedProjects: [String] {
        projectOrder.filter { tasksByProject[$0] != nil }
    }

    /// The tasks in display order, capped at `limit` when given; `hidden` counts what the cap left out.
    func sections(limit: Int? = nil) -> (sections: [TaskSection], hidden: Int) {
        var remaining = limit ?? .max
        var result: [TaskSection] = []
        for project in orderedProjects where remaining > 0 {
            let tasks = Array((tasksByProject[project] ?? []).prefix(remaining))
            remaining -= tasks.count
            result.append(TaskSection(project: project, tasks: tasks))
        }
        return (result, max(0, orderedTasks.count - result.reduce(0) { $0 + $1.tasks.count }))
    }

    // MARK: - Private

    private var orderedTasks: [TodoTask] {
        orderedProjects.flatMap { tasksByProject[$0] ?? [] }
    }

    /// Groups `tasks` by project. Projects keep the order they first appear in.
    private func setTasks(_ tasks: [TodoTask]) {
        tasksByProject = Dictionary(grouping: tasks, by: \.projectName)
        var seen = Set<String>()
        projectOrder = tasks.map(\.projectName).filter { seen.insert($0).inserted }
    }

    private func loadProjects() async {
        isLoadingProjects = true
        projectsLoadFailed = false
        do {
            availableProjects = try await service.fetchProjects()
        } catch {
            projectsLoadFailed = true
            SonasLogger.error(SonasLogger.tasks, "TasksViewModel: fetchProjects failed", error: error)
        }
        isLoadingProjects = false
    }

    private func fetchLive() async {
        guard service.isConnected else {
            isLoading = false
            return
        }
        do {
            let tasks = try await service.fetchTasks()
            setTasks(tasks.filter { $0.id != pendingUndo?.id })
            lastUpdated = Date()
            error = nil
            liveDataFailed = false
            isLoading = false
            try? await cache.saveTasks(tasks)
        } catch TaskServiceError.authenticationFailed {
            error = PanelError(
                title: "Todoist Disconnected",
                message: "Re-connect in Settings.",
                isRetryable: false,
                offersSettings: true,
            )
            liveDataFailed = false
            isLoading = false
        } catch {
            if tasksByProject.isEmpty {
                self.error = PanelError(
                    title: "Tasks Unavailable",
                    message: error.localizedDescription,
                    isRetryable: true,
                )
            }
            liveDataFailed = !tasksByProject.isEmpty
            isLoading = false
        }
    }

    private func startRefreshTimer() {
        // start() runs each time the panel appears; replace the timer instead of stacking another.
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.fetchLive() }
        }
    }
}

struct TaskSection: Identifiable, Equatable {
    let project: String
    let tasks: [TodoTask]
    var id: String {
        project
    }
}
