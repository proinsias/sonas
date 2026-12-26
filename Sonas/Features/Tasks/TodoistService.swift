import Foundation

// MARK: - TaskServiceProtocol (T053)

@MainActor
protocol TaskServiceProtocol: AnyObject, Sendable {
    func fetchTasks() async throws -> [TodoTask]
    func fetchProjects() async throws -> [TaskProject]
    func completeTask(id: String) async throws
    func connectTodoist(apiToken: String) async throws
    func disconnectTodoist() async
    var isConnected: Bool { get }
}

// MARK: - TaskServiceError

enum TaskServiceError: LocalizedError {
    case authenticationFailed
    case rateLimitExceeded(retryAfter: TimeInterval)
    case networkError(Error)
    case notConnected

    var errorDescription: String? {
        switch self {
        case .authenticationFailed:
            "Todoist token invalid. Re-connect in Settings."
        case let .rateLimitExceeded(retry):
            "Rate limit reached. Retry in \(Int(retry)) seconds."
        case let .networkError(err):
            "Network error: \(err.localizedDescription)"
        case .notConnected:
            "Connect your Todoist account in Settings."
        }
    }
}

// MARK: - TodoistService (T055)

// Todoist API v1 — personal API token auth, cursor pagination, optimistic complete + rollback.

@MainActor
final class TodoistService: TaskServiceProtocol {
    private enum Endpoint {
        static let base = "https://api.todoist.com/api/v1"
        static let projects = "\(base)/projects"
        static let tasks = "\(base)/tasks"

        /// The id comes from the API, but it is still encoded so it can only ever be one path segment.
        static func closeTask(id: String) -> String {
            let escaped = id.addingPercentEncoding(withAllowedCharacters: OAuthForm.unreserved) ?? id
            return "\(base)/tasks/\(escaped)/close"
        }
    }

    private let session: URLSession
    private let tokenOverride: String?
    private let config: AppConfiguration

    /// - Parameters:
    ///   - token: Used in place of the stored token (tests).
    ///   - config: Where the chosen projects are read from; tests pass their own so they leave the app's alone.
    init(session: URLSession = .shared, token: String? = nil, config: AppConfiguration = .shared) {
        self.session = session
        tokenOverride = token
        self.config = config
    }

    private var resolvedToken: String? {
        tokenOverride ?? config.todoistAPIToken
    }

    /// Read from the keychain each time, not kept from launch: the token syncs through iCloud Keychain, so
    /// another device can connect or disconnect Todoist while this app runs (the Apple TV is rarely relaunched).
    var isConnected: Bool {
        resolvedToken != nil
    }

    // MARK: - TaskServiceProtocol

    /// Checks the token with Todoist, then stores it. A mistyped or revoked token used to be stored, and synced
    /// to every device, as if it worked: Settings said "Connected" while the Tasks panel said "Disconnected".
    /// Throws `.authenticationFailed` when Todoist refuses the token; nothing is stored then.
    func connectTodoist(apiToken: String) async throws {
        // Pasted tokens often carry a trailing space or newline, which Todoist refuses.
        let token = apiToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw TaskServiceError.authenticationFailed }
        _ = try await fetchProjects(token: token)
        config.todoistAPIToken = token
        SonasLogger.tasks.info("TodoistService: connected")
    }

    func disconnectTodoist() async {
        config.todoistAPIToken = nil
        SonasLogger.tasks.info("TodoistService: disconnected")
    }

    /// The open tasks of the chosen projects (all projects when none are chosen), project by project in
    /// Todoist's order.
    ///
    /// Two lists, fetched side by side: the projects and every open task. One task list replaces a request
    /// per project, each of which used to wait 300 ms first, so a refresh no longer grows with the number
    /// of projects.
    func fetchTasks() async throws -> [TodoTask] {
        guard let token = resolvedToken else {
            throw TaskServiceError.notConnected
        }
        SonasLogger.tasks.info("TodoistService: fetchTasks")

        async let projectList = fetchProjects()
        async let taskList = fetchAllTasks(token: token)
        let (projects, tasks) = try await (projectList, taskList)
        return Self.arrange(tasks, in: projects, selected: config.selectedTodoistProjectIDs)
    }

    /// Orders `tasks` for the panel: grouped by project in `projects` order, keeping the API's order inside each
    /// project (renumbered from 0 per project), with each task's project name filled in. Tasks of a project that is
    /// not in `projects` are left out, and so are those of a project not in `selected` when `selected` names at
    /// least one project in `projects`. Saved IDs that match no project are ignored.
    ///
    /// ```swift
    /// let projects = [TaskProject(id: "p2", name: "Home"), TaskProject(id: "p1", name: "School")]
    /// let arranged = TodoistService.arrange(tasks, in: projects, selected: [])
    /// // Home's tasks first, then School's.
    /// ```
    static func arrange(_ tasks: [TodoTask], in projects: [TaskProject], selected: [String]) -> [TodoTask] {
        let byProject = Dictionary(grouping: tasks, by: \.projectID)
        // A saved ID that matches no project (deleted or archived in Todoist, or from an account that was
        // disconnected) must not hide everything: Settings then shows nothing ticked, which it says means "all".
        let chosen = projects.filter { selected.contains($0.id) }
        let shown = chosen.isEmpty ? projects : chosen
        // Numbered over every project, not just the chosen ones, so a name matches the one Settings shows.
        let names = sectionNames(for: projects)
        return shown.flatMap { project in
            (byProject[project.id] ?? []).enumerated().map { index, task in
                TodoTask(
                    id: task.id, content: task.content, description: task.description,
                    projectID: task.projectID, projectName: names[project.id] ?? project.name,
                    due: task.due, priority: task.priority,
                    isCompleted: task.isCompleted, isCompleting: task.isCompleting,
                    createdAt: task.createdAt, orderIndex: index
                )
            }
        }
    }

    /// The name each project's tasks are shown under. The panel groups tasks by this name, and
    /// Todoist allows two projects with the same one (a "Groceries" under both "Home" and "Cottage"), whose tasks
    /// then merged into one section with their positions interleaved. A repeated name gets a number: the second
    /// "Groceries" is "Groceries (2)". Keyed by project ID.
    static func sectionNames(for projects: [TaskProject]) -> [String: String] {
        var seen: [String: Int] = [:]
        var names: [String: String] = [:]
        for project in projects where names[project.id] == nil {
            let count = seen[project.name, default: 0] + 1
            seen[project.name] = count
            names[project.id] = count == 1 ? project.name : "\(project.name) (\(count))"
        }
        return names
    }

    func fetchProjects() async throws -> [TaskProject] {
        guard let token = resolvedToken else {
            throw TaskServiceError.notConnected
        }
        return try await fetchProjects(token: token)
    }

    private func fetchProjects(token: String) async throws -> [TaskProject] {
        var allProjects: [TaskProject] = []
        var cursor: String?
        var pages = 0

        repeat {
            let url = try Self.pageURL(Endpoint.projects, cursor: cursor)
            var request = URLRequest(url: url)
            request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw TaskServiceError.networkError(NSError(domain: "Todoist", code: -1))
            }
            switch http.statusCode {
            case 200:
                let decoded = try JSONDecoder().decode(
                    TodoistPagedResponse<TodoistProjectResponse>.self, from: data
                )
                allProjects.append(contentsOf: decoded.results.map {
                    TaskProject(id: $0.id, name: $0.name, order: $0.childOrder)
                })
                cursor = decoded.nextCursor
            default:
                throw Self.failure(for: http)
            }
            pages += 1
        } while Self.hasNextPage(cursor: cursor, pagesRead: pages, of: "projects")

        // Todoist's own order, not alphabetical. A stable sort keeps the API order where it gives none.
        return allProjects.enumerated()
            .sorted { ($0.element.order ?? .max, $0.offset) < ($1.element.order ?? .max, $1.offset) }
            .map(\.element)
    }

    func completeTask(id: String) async throws {
        guard let token = resolvedToken else {
            throw TaskServiceError.notConnected
        }
        guard let url = URL(string: Endpoint.closeTask(id: id)) else {
            throw TaskServiceError.networkError(NSError(domain: "Todoist", code: -1))
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { return }

        switch http.statusCode {
        case 200, 204:
            SonasLogger.tasks.info("TodoistService: task \(id) completed")
        default:
            throw Self.failure(for: http)
        }
    }

    // MARK: - Private

    /// The error for a response that isn't a success, shared by every request so they handle 401 and 429 alike
    /// (listing projects used to have no 429 case).
    static func failure(for http: HTTPURLResponse) -> TaskServiceError {
        switch http.statusCode {
        case 401: .authenticationFailed
        case 429: .rateLimitExceeded(retryAfter: Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60)
        default: .networkError(NSError(domain: "Todoist", code: http.statusCode))
        }
    }

    /// Most items the API returns in one page (its maximum), so a typical family list arrives in one request.
    static let pageSize = 200

    /// Most pages read for one list (10,000 items), so a server that kept sending a cursor can't keep the panel
    /// loading for ever.
    static let maxPages = 50

    /// True when there is a next page to read: `cursor` is set and fewer than `maxPages` pages were read. At the
    /// cap, the pages read so far are kept and the rest is skipped, with a log entry.
    static func hasNextPage(cursor: String?, pagesRead: Int, of list: String) -> Bool {
        guard cursor != nil else { return false }
        guard pagesRead < maxPages else {
            SonasLogger.tasks.warning("TodoistService: stopped reading \(list) after \(pagesRead) pages")
            return false
        }
        return true
    }

    /// `base` with the page size and, after the first page, the cursor. The cursor is opaque, so it is
    /// percent-encoded in full: a `+` or `=` left as it is would reach the server changed.
    ///
    /// ```swift
    /// try TodoistService.pageURL("https://api.todoist.com/api/v1/tasks", cursor: "a+b=")
    /// // https://api.todoist.com/api/v1/tasks?limit=200&cursor=a%2Bb%3D
    /// ```
    static func pageURL(_ base: String, cursor: String?) throws -> URL {
        var query = "limit=\(pageSize)"
        if let cursor {
            query += "&cursor=" + (cursor.addingPercentEncoding(withAllowedCharacters: OAuthForm.unreserved) ?? cursor)
        }
        guard var components = URLComponents(string: base) else {
            throw TaskServiceError.networkError(NSError(domain: "Todoist", code: -1))
        }
        components.percentEncodedQuery = query
        guard let url = components.url else {
            throw TaskServiceError.networkError(NSError(domain: "Todoist", code: -1))
        }
        return url
    }

    /// Every open task the token can see, following the cursor until the last page.
    private func fetchAllTasks(token: String) async throws -> [TodoTask] {
        var tasks: [TodoTask] = []
        var cursor: String?
        var pages = 0

        repeat {
            var request = try URLRequest(url: Self.pageURL(Endpoint.tasks, cursor: cursor))
            request.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

            let (data, response) = try await session.data(for: request)
            // A non-HTTP answer used to end the loop and return a partial list as if it were complete.
            guard let http = response as? HTTPURLResponse else {
                throw TaskServiceError.networkError(NSError(domain: "Todoist", code: -1))
            }

            guard http.statusCode == 200 else { throw Self.failure(for: http) }

            let decoded = try JSONDecoder().decode(TodoistPagedResponse<TodoistTask>.self, from: data)
            tasks.append(contentsOf: decoded.results.map { $0.toTodoTask() })
            cursor = decoded.nextCursor
            pages += 1
        } while Self.hasNextPage(cursor: cursor, pagesRead: pages, of: "tasks")

        return tasks
    }
}

// MARK: - Todoist API response types

private struct TodoistPagedResponse<T: Decodable>: Decodable {
    let results: [T]
    let nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case results
        case nextCursor = "next_cursor"
    }
}

private struct TodoistProjectResponse: Decodable {
    let id: String
    let name: String
    /// Position in the user's Todoist sidebar. Absent for some project kinds.
    let childOrder: Int?

    enum CodingKeys: String, CodingKey {
        case id, name
        case childOrder = "child_order"
    }
}

private struct TodoistTask: Decodable {
    let id: String
    let content: String
    let description: String
    let projectID: String
    let priority: Int
    let due: TodoistDue?

    enum CodingKeys: String, CodingKey {
        case id, content, description, priority, due
        case projectID = "project_id"
    }

    /// The task without its project name or position; `TodoistService.arrange` adds both.
    func toTodoTask() -> TodoTask {
        let taskDue: TaskDue? = due.map {
            TaskDue(date: $0.date.flatMap { TodoistDueDate.parse($0) }, string: $0.string, isRecurring: $0.isRecurring)
        }
        return TodoTask(
            id: id, content: content, description: description,
            projectID: projectID, projectName: "",
            due: taskDue,
            priority: TaskPriority(todoistPriority: priority),
            isCompleted: false, isCompleting: false,
            createdAt: nil, orderIndex: 0
        )
    }
}

private struct TodoistDue: Decodable {
    let date: String?
    let string: String
    let isRecurring: Bool

    enum CodingKeys: String, CodingKey {
        case date, string
        case isRecurring = "is_recurring"
    }
}

// MARK: - TodoistDueDate

/// Reads the `date` of a Todoist due date, which comes in three forms:
///
/// - `2026-12-24`: a whole day, read as that day's midnight in the device's time zone.
/// - `2026-12-24T16:30:00`: a "floating" time, the same clock time wherever the user is, read in the device's
///   time zone. Most timed tasks ("tomorrow at 4pm") look like this.
/// - `2026-12-24T16:30:00Z` (or with an offset): a fixed moment.
///
/// Only the last form parsed before, so a task due at a time had no date and was never shown as overdue.
enum TodoistDueDate {
    static func parse(_ string: String, timeZone: TimeZone = .current) -> Date? {
        if let fixed = try? Date(string, strategy: .iso8601) { return fixed }
        if let fixed = try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return fixed
        }
        let calendar = Calendar(identifier: .gregorian)
        let parts = string.split(separator: "T", maxSplits: 1)
        guard let datePart = parts.first else { return nil }
        let day = datePart.split(separator: "-").compactMap { Int($0) }
        guard day.count == 3 else { return nil }
        var components = DateComponents(
            calendar: calendar, timeZone: timeZone, year: day[0], month: day[1], day: day[2]
        )
        if parts.count == 2 {
            let time = parts[1].split(separator: ":").compactMap { Int($0) }
            guard time.count >= 2 else { return nil }
            components.hour = time[0]
            components.minute = time[1]
            components.second = time.count > 2 ? time[2] : 0
        }
        guard components.isValidDate(in: calendar) else { return nil }
        return components.date
    }
}
