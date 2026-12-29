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
    /// The project tab chosen on the panel; nil is the "All" tab. Not saved between launches.
    private(set) var selectedProject: String?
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
    private var projectsLoad: Task<Void, Never>?
    /// When the last live fetch began, whether or not it worked.
    private var lastFetchAttempt: Date?
    /// Counts live fetches, so one that answers after a newer one began is dropped.
    private var fetchGeneration = 0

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

    /// Loads the cache, fetches, then refreshes on a timer until `stop()`. For the Apple TV, which shows the
    /// tasks for the app's lifetime; panels use `run()`.
    func start() async {
        await prepare()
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

    /// Connects with `apiToken`. Throws, leaving Todoist disconnected, when the service refuses the token.
    func connectTodoist(apiToken: String) async throws {
        try await service.connectTodoist(apiToken: apiToken)
        isConnected = true
        await loadProjects()
        // Fetch now; the panel's `run()` (or the Apple TV's timer) keeps it fresh. `start()` here used to leave
        // a refresh timer running that no panel would stop.
        await prepare()
        await fetchLive()
    }

    func disconnectTodoist() async {
        await service.disconnectTodoist()
        clearAfterDisconnect()
        // Otherwise the next account connected here shows this one's tasks until its first fetch lands.
        try? await cache.saveTasks([])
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

    /// Switches the panel to one project's tasks, or back to all of them with nil.
    func selectProject(_ project: String?) {
        selectedProject = project
    }

    func dismissToast() {
        completionErrorToast = nil
    }

    // MARK: - Display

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

    /// Loads the project list once at a time. The Tasks panel and Settings both ask for it when they appear,
    /// and a load that ran inside the caller's own task failed whenever that view went away mid-request.
    /// Running it as its own task lets later callers wait for the same load, and a cancelled caller
    /// leaves it running.
    private func loadProjects() async {
        if let projectsLoad {
            await projectsLoad.value
            return
        }
        let load = Task { await self.fetchProjectList() }
        projectsLoad = load
        await load.value
        projectsLoad = nil
    }

    private func fetchProjectList() async {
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
        lastFetchAttempt = .now
        followSyncedConnection()
        guard isConnected else {
            isLoading = false
            return
        }
        fetchGeneration += 1
        let generation = fetchGeneration
        let tasks: [TodoTask]
        do {
            tasks = try await service.fetchTasks()
        } catch {
            // Fetches overlap when Settings changes the chosen projects, or after a disconnect: only the
            // newest one may change what is shown.
            guard generation == fetchGeneration else { return }
            showFetchFailure(error)
            return
        }
        guard generation == fetchGeneration else { return }
        setTasks(tasks.filter { $0.id != pendingUndo?.id })
        lastUpdated = Date()
        error = nil
        liveDataFailed = false
        isLoading = false
        try? await cache.saveTasks(tasks)
    }

    private func startRefreshTimer() {
        // start() runs each time the panel appears; replace the timer instead of stacking another.
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.fetchLive() }
        }
    }
}

// MARK: - Refresh loop

extension TasksViewModel {
    /// Keeps the tasks current while the calling panel shows them; attach with `.task`, so leaving the panel ends
    /// the loop.
    ///
    /// Each pass fetches only when no fetch has begun within the refresh interval, so coming back to the panel,
    /// or the dashboard card and the Tasks screen overlapping, reuses the list on screen instead of fetching it
    /// again.
    func run() async {
        await prepare()
        while !Task.isCancelled {
            if isDue { await fetchLive() }
            try? await Task.sleep(for: .seconds(refreshInterval))
        }
    }

    /// True when no live fetch has begun within the refresh interval.
    private var isDue: Bool {
        guard let lastFetchAttempt else { return true }
        return Date.now.timeIntervalSince(lastFetchAttempt) >= refreshInterval
    }

    /// The project list, if not loaded yet, and the cached tasks while nothing newer is on screen.
    private func prepare() async {
        followSyncedConnection()
        if isConnected, availableProjects.isEmpty, !projectsLoadFailed {
            await loadProjects()
        }
        guard lastUpdated == nil else { return }
        let cached = await cache.loadTasks()
        if !cached.isEmpty {
            // The cache gives the tasks back in the order saved, Todoist's. Sorting them here by project name
            // put the projects in A to Z order until the live list arrived.
            setTasks(cached)
            lastUpdated = await cache.loadTasksSavedAt()
            isLoading = false
        }
    }
}

// MARK: - Fetch failures

extension TasksViewModel {
    /// Shows why a live fetch failed: a refused token as a disconnect, anything else as an error when nothing
    /// is on screen, or as the offline badge over the tasks already shown.
    private func showFetchFailure(_ failure: Error) {
        if let serviceError = failure as? TaskServiceError, case .authenticationFailed = serviceError {
            error = PanelError(
                title: "Todoist Disconnected",
                message: "Re-connect in Settings.",
                isRetryable: false,
                offersSettings: true,
            )
            liveDataFailed = false
        } else {
            if tasksByProject.isEmpty {
                error = PanelError(
                    title: "Tasks Unavailable",
                    message: failure.localizedDescription,
                    isRetryable: true,
                )
            }
            liveDataFailed = !tasksByProject.isEmpty
        }
        isLoading = false
    }
}

// MARK: - Connection state

extension TasksViewModel {
    /// Forgets the account's tasks and projects, after a disconnect here or on another device.
    private func clearAfterDisconnect() {
        // A fetch still in flight belongs to the old connection: its answer is dropped.
        fetchGeneration += 1
        isConnected = false
        availableProjects = []
        isLoadingProjects = false
        projectsLoadFailed = false
        setTasks([])
        pendingUndo = nil
        error = nil
        liveDataFailed = false
        lastUpdated = nil
        isLoading = false
    }

    /// Takes up a connect or disconnect made on another device: the token lives in the iCloud-synced keychain,
    /// and the Apple TV in particular runs for days. Called before each fetch, so the panels and the TV tile
    /// follow within one refresh interval. The disk cache is kept, so a keychain read that fails once only
    /// hides the tasks until the next pass.
    private func followSyncedConnection() {
        let connected = service.isConnected
        guard connected != isConnected else { return }
        if connected {
            SonasLogger.tasks.info("TasksViewModel: Todoist connected on another device")
            isConnected = true
            isLoading = true
        } else {
            SonasLogger.tasks.info("TasksViewModel: Todoist disconnected on another device")
            clearAfterDisconnect()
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
