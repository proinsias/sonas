import Foundation
@testable import Sonas
import Testing

// MARK: - TodoistContractTests (T056)

// 🔴 TEST-FIRST GATE — run before TodoistService (T055)

final class TodoistURLProtocolStub: URLProtocol {
    struct StubResponse {
        var data: Data
        var statusCode: Int
        var headers: [String: String]
    }

    /// Replies by path, or by path and cursor as `"<path>?cursor=<cursor>"` for a later page.
    nonisolated(unsafe) static var responses: [String: StubResponse] = [:]
    /// Every request served, in order. Behind a lock: the project and task lists are fetched side by side.
    static var requests: [URLRequest] {
        get { lock.withLock { served } }
        set { lock.withLock { served = newValue } }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var served: [URLRequest] = []

    override static func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.contains("todoist.com") == true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.lock.withLock { Self.served.append(request) }
        let path = request.url?.path ?? ""
        let cursor = request.url
            .flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
            .queryItems?.first { $0.name == "cursor" }?.value
        let stub = cursor.flatMap { Self.responses["\(path)?cursor=\($0)"] } ?? Self.responses[path]
            ?? StubResponse(data: Data(), statusCode: 404, headers: [:])
        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url, statusCode: stub.statusCode,
                  httpVersion: nil, headerFields: stub.headers,
              )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
@Suite("Todoist Service Contract Tests", .serialized)
struct TodoistContractTests {
    init() {
        TodoistURLProtocolStub.responses = [:]
        TodoistURLProtocolStub.requests = []
    }

    /// The project choice comes from a defaults suite of the test's own, so the app's real choice is left alone.
    private func makeService(token: String? = "stub-token", selected: [String] = []) -> TodoistService {
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.protocolClasses = [TodoistURLProtocolStub.self]
        let suite = "TodoistContractTests.\(UUID().uuidString)"
        let config = AppConfiguration(defaults: UserDefaults(suiteName: suite) ?? .standard)
        config.selectedTodoistProjectIDs = selected
        return TodoistService(session: URLSession(configuration: sessionConfig), token: token, config: config)
    }

    private static func page(_ results: String, next cursor: String?) -> TodoistURLProtocolStub.StubResponse {
        let next = cursor.map { "\"\($0)\"" } ?? "null"
        let body = #"{"results":[\#(results)],"next_cursor":\#(next)}"#
        return .init(data: Data(body.utf8), statusCode: 200, headers: [:])
    }

    private static func project(_ id: String) -> String {
        #"{"id":"\#(id)","name":"\#(id)"}"#
    }

    private static func task(_ id: String, project: String) -> String {
        #"{"id":"\#(id)","content":"\#(id)","description":"","project_id":"\#(project)","priority":1,"due":null}"#
    }

    private static func cursors(of path: String) -> [String?] {
        TodoistURLProtocolStub.requests
            .filter { $0.url?.path == path }
            .map { request in
                request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
                    .queryItems?.first { $0.name == "cursor" }?.value
            }
    }

    // MARK: - T056.1: Tasks grouped by projectName

    @Test
    func `given projects and tasks stubs when fetchTasks called then tasks_grouped_by_projectName`() async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = .init(
            data: Data("""
            {"results":[{"id":"proj1","name":"Home"},{"id":"proj2","name":"Admin"}],"next_cursor":null}
            """.utf8),
            statusCode: 200, headers: [:],
        )
        TodoistURLProtocolStub.responses["/api/v1/tasks"] = .init(
            data: Data("""
            {"results":[{"id":"t1","content":"Buy milk","description":"",
            "project_id":"proj1","priority":2,"due":null}],"next_cursor":null}
            """.utf8),
            statusCode: 200, headers: [:],
        )

        let service = makeService()

        let tasks = try await service.fetchTasks()
        #expect(tasks.map(\.id) == ["t1"], "Tasks must be returned from stub")
        #expect(tasks.map(\.projectName) == ["Home"], "Each task carries its project's name")
    }

    // MARK: - T056.2: completeTask succeeds on 200 (API v1 returns 200, not 204)

    @Test
    func `given close endpoint returns 200 when completeTask called then no_error_thrown`() async throws {
        let taskID = "task-abc"
        TodoistURLProtocolStub.responses["/api/v1/tasks/\(taskID)/close"] = .init(
            data: Data(), statusCode: 200, headers: [:],
        )

        let service = makeService()
        try await service.completeTask(id: taskID)
        // No error = test passes
    }

    // MARK: - T056.3: completeTask throws rateLimitExceeded on 429

    @Test
    func `given close endpoint returns 429 with Retry_After when completeTask called then throws_rateLimitExceeded`(
    ) async throws {
        let taskID = "task-xyz"
        TodoistURLProtocolStub.responses["/api/v1/tasks/\(taskID)/close"] = .init(
            // Not 60, the default, so the header is shown to be read.
            data: Data(), statusCode: 429, headers: ["Retry-After": "17"],
        )

        let service = makeService()
        let error = await #expect(throws: TaskServiceError.self) {
            try await service.completeTask(id: taskID)
        }

        // Any TaskServiceError used to pass.
        guard case let .rateLimitExceeded(retryAfter)? = error else {
            Issue.record("expected rateLimitExceeded, got \(String(describing: error))")
            return
        }
        #expect(retryAfter == 17)
    }

    // MARK: - T095.1: fetchProjects returns TaskProject array

    @Test
    func `given projects endpoint when fetchProjects called then returns_array_of_TaskProject_with_correct_names`(
    ) async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = .init(
            data: Data("""
            {"results":[{"id":"proj1","name":"Home"},{"id":"proj2","name":"Admin"}],"next_cursor":null}
            """.utf8),
            statusCode: 200, headers: [:],
        )

        let service = makeService()
        let projects = try await service.fetchProjects()

        #expect(projects.count == 2, "fetchProjects must return all projects from the API")
        #expect(projects[0].id == "proj1")
        #expect(projects[0].name == "Home")
        #expect(projects[1].id == "proj2")
        #expect(projects[1].name == "Admin")
    }

    // MARK: - T095.2: fetchTasks populates projectName from project list

    @Test
    func `given projects and tasks stubs when fetchTasks called then tasks_have_projectName_populated`() async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = .init(
            data: Data("""
            {"results":[{"id":"proj1","name":"Home"}],"next_cursor":null}
            """.utf8),
            statusCode: 200, headers: [:],
        )
        TodoistURLProtocolStub.responses["/api/v1/tasks"] = .init(
            data: Data("""
            {"results":[{"id":"t1","content":"Buy milk","description":"",
            "project_id":"proj1","priority":2,"due":null}],"next_cursor":null}
            """.utf8),
            statusCode: 200, headers: [:],
        )

        let service = makeService()

        let tasks = try await service.fetchTasks()
        #expect(tasks.first?.projectName == "Home", "projectName must be populated from the projects list")
    }

    // MARK: - Paging

    @Test
    func `given projects on two pages when fetchProjects called then both pages are read in order`() async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = Self.page(Self.project("p1"), next: "c+2=")
        TodoistURLProtocolStub.responses["/api/v1/projects?cursor=c+2="] = Self.page(Self.project("p2"), next: nil)

        let projects = try await makeService().fetchProjects()

        #expect(projects.map(\.id) == ["p1", "p2"])
        // The second request carries the cursor, encoded so `+` and `=` reach the server as they are.
        #expect(Self.cursors(of: "/api/v1/projects") == [nil, "c+2="])
        let lastURL = TodoistURLProtocolStub.requests.last?.url?.absoluteString ?? ""
        #expect(lastURL.hasSuffix("cursor=c%2B2%3D"))
    }

    @Test
    func `given tasks on two pages when fetchTasks called then tasks of both pages are returned`() async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = Self.page(Self.project("p1"), next: nil)
        TodoistURLProtocolStub.responses["/api/v1/tasks"] = Self.page(Self.task("t1", project: "p1"), next: "next")
        TodoistURLProtocolStub.responses["/api/v1/tasks?cursor=next"] = Self.page(
            Self.task("t2", project: "p1"), next: nil
        )

        let tasks = try await makeService().fetchTasks()

        #expect(tasks.map(\.id) == ["t1", "t2"])
        #expect(Self.cursors(of: "/api/v1/tasks") == [nil, "next"])
    }

    /// A server that keeps sending a cursor must not keep the Tasks panel loading for ever.
    @Test
    func `given a server that always sends a cursor when fetchProjects called then it stops at the page cap`(
    ) async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = Self.page(Self.project("p1"), next: "again")

        let projects = try await makeService().fetchProjects()

        #expect(TodoistURLProtocolStub.requests.count == TodoistService.maxPages)
        #expect(projects.count == TodoistService.maxPages)
    }

    @Test
    func `given a server that always sends a cursor when fetchTasks called then the task list stops at the cap`(
    ) async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = Self.page(Self.project("p1"), next: nil)
        TodoistURLProtocolStub.responses["/api/v1/tasks"] = Self.page(Self.task("t1", project: "p1"), next: "again")

        let tasks = try await makeService().fetchTasks()

        #expect(Self.cursors(of: "/api/v1/tasks").count == TodoistService.maxPages)
        #expect(tasks.count == TodoistService.maxPages)
    }

    // MARK: - Project choice

    @Test
    func `given one chosen project when fetchTasks called then only its tasks are returned`() async throws {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = Self.page(
            [Self.project("p1"), Self.project("p2")].joined(separator: ","), next: nil
        )
        TodoistURLProtocolStub.responses["/api/v1/tasks"] = Self.page(
            [Self.task("t1", project: "p1"), Self.task("t2", project: "p2")].joined(separator: ","), next: nil
        )

        let tasks = try await makeService(selected: ["p2"]).fetchTasks()

        #expect(tasks.map(\.id) == ["t2"])
    }

    // MARK: - Connecting

    /// Checking the token before storing it is what keeps a mistyped one from showing as "Connected". Only the
    /// refused case is tested: a successful connect stores the token in the app's real shared keychain.
    @Test
    func `given Todoist refuses the token when connectTodoist called then it throws authenticationFailed`() async {
        TodoistURLProtocolStub.responses["/api/v1/projects"] = .init(data: Data(), statusCode: 401, headers: [:])
        let service = makeService(token: nil)

        let error = await #expect(throws: TaskServiceError.self) {
            try await service.connectTodoist(apiToken: " mistyped-token\n")
        }

        guard case .authenticationFailed? = error else {
            Issue.record("expected authenticationFailed, got \(String(describing: error))")
            return
        }

        let authorization = TodoistURLProtocolStub.requests.first?.value(forHTTPHeaderField: "Authorization")
        // A pasted token's stray space and newline are trimmed before use.
        #expect(authorization == "Bearer mistyped-token")
        #expect(TodoistURLProtocolStub.requests.count == 1)
    }

    @Test
    func `given a token of only spaces when connectTodoist called then nothing is sent`() async {
        let service = makeService(token: nil)

        await #expect(throws: TaskServiceError.self) {
            try await service.connectTodoist(apiToken: "  \n")
        }

        #expect(TodoistURLProtocolStub.requests.isEmpty)
    }
}
