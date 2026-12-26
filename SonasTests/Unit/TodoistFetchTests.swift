import Foundation
@testable import Sonas
import Testing

// MARK: - TodoistFetchTests

/// The task list arrives in one request for every project, so `TodoistService.arrange` puts it back into the
/// panel's order. These tests pin that order, the page URL and the due dates.
@MainActor
@Suite("Todoist fetch")
struct TodoistFetchTests {
    // MARK: Helpers

    private func task(_ id: String, project: String) -> TodoTask {
        TodoTask(
            id: id, content: id, description: "", projectID: project, projectName: "",
            due: nil, priority: .normal, isCompleted: false, isCompleting: false, createdAt: nil, orderIndex: 0
        )
    }

    private let projects = [TaskProject(id: "home", name: "Home"), TaskProject(id: "school", name: "School")]

    // MARK: arrange

    @Test
    func `given tasks from two projects mixed together when arranged then they follow the project order`() {
        let tasks = [task("s1", project: "school"), task("h1", project: "home"), task("s2", project: "school")]

        let arranged = TodoistService.arrange(tasks, in: projects, selected: [])

        #expect(arranged.map(\.id) == ["h1", "s1", "s2"])
        #expect(arranged.map(\.projectName) == ["Home", "School", "School"])
        #expect(arranged.map(\.orderIndex) == [0, 0, 1], "Positions count from 0 inside each project")
    }

    @Test
    func `given one chosen project when arranged then only its tasks are kept`() {
        let tasks = [task("s1", project: "school"), task("h1", project: "home")]

        let arranged = TodoistService.arrange(tasks, in: projects, selected: ["school"])

        #expect(arranged.map(\.id) == ["s1"])
    }

    /// The chosen project was deleted or archived in Todoist, or belongs to an account since disconnected.
    /// Settings then shows nothing ticked, which it says means "all".
    @Test
    func `given only chosen projects that no longer exist when arranged then every project is shown`() {
        let tasks = [task("s1", project: "school"), task("h1", project: "home")]

        let arranged = TodoistService.arrange(tasks, in: projects, selected: ["gone"])

        #expect(arranged.map(\.id) == ["h1", "s1"])
    }

    @Test
    func `given a chosen project and one that no longer exists when arranged then only the chosen one is kept`() {
        let tasks = [task("s1", project: "school"), task("h1", project: "home")]

        let arranged = TodoistService.arrange(tasks, in: projects, selected: ["gone", "school"])

        #expect(arranged.map(\.id) == ["s1"])
    }

    /// Todoist allows two projects with one name; the panel groups by name, so they must not merge.
    @Test
    func `given two projects with the same name when arranged then their tasks stay in separate sections`() {
        let groceries = [TaskProject(id: "g1", name: "Groceries"), TaskProject(id: "g2", name: "Groceries")]
        let tasks = [task("b", project: "g2"), task("a", project: "g1"), task("c", project: "g2")]

        let arranged = TodoistService.arrange(tasks, in: groceries, selected: [])

        #expect(arranged.map(\.id) == ["a", "b", "c"])
        #expect(arranged.map(\.projectName) == ["Groceries", "Groceries (2)", "Groceries (2)"])
        #expect(arranged.map(\.orderIndex) == [0, 0, 1])
        // Settings lists them under the same names.
        #expect(TodoistService.sectionNames(for: groceries) == ["g1": "Groceries", "g2": "Groceries (2)"])
    }

    @Test
    func `given a task whose project is not listed when arranged then it is left out`() {
        let arranged = TodoistService.arrange([task("x", project: "archived")], in: projects, selected: [])

        #expect(arranged.isEmpty)
    }

    // MARK: pageURL

    @Test
    func `given no cursor when the page URL is built then it asks for the largest page`() throws {
        let url = try TodoistService.pageURL("https://api.todoist.com/api/v1/tasks", cursor: nil)

        #expect(url.absoluteString == "https://api.todoist.com/api/v1/tasks?limit=200")
    }

    @Test
    func `given a cursor with reserved characters when the page URL is built then they are percent encoded`() throws {
        let url = try TodoistService.pageURL("https://api.todoist.com/api/v1/tasks", cursor: "a+b/c=")

        #expect(url.absoluteString == "https://api.todoist.com/api/v1/tasks?limit=200&cursor=a%2Bb%2Fc%3D")
    }

    @Test
    func `given a cursor with non-ASCII letters when the page URL is built then they are percent encoded`() throws {
        let url = try TodoistService.pageURL("https://api.todoist.com/api/v1/tasks", cursor: "é1")

        #expect(url.absoluteString == "https://api.todoist.com/api/v1/tasks?limit=200&cursor=%C3%A91")
    }

    // MARK: failure(for:)

    private func response(_ status: Int, headers: [String: String] = [:]) throws -> HTTPURLResponse {
        // Two `#require`s: one nested inside another fails to compile ("recursive expansion of macro").
        let url = try #require(URL(string: "https://api.todoist.com"))
        return try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers))
    }

    @Test
    func `given a 429 with Retry-After when the failure is read then it waits that long`() throws {
        let error = try TodoistService.failure(for: response(429, headers: ["Retry-After": "5"]))
        guard case let .rateLimitExceeded(retry) = error else { Issue.record("got \(error)"); return }
        #expect(retry == 5)
    }

    @Test
    func `given a 429 without Retry-After when the failure is read then it waits a minute`() throws {
        let error = try TodoistService.failure(for: response(429))
        guard case let .rateLimitExceeded(retry) = error else { Issue.record("got \(error)"); return }
        #expect(retry == 60)
    }

    @Test
    func `given a 401 when the failure is read then the token is invalid`() throws {
        let error = try TodoistService.failure(for: response(401))
        guard case .authenticationFailed = error else { Issue.record("got \(error)"); return }
    }

    // MARK: TodoistDueDate

    private static let dublin = TimeZone(identifier: "Europe/Dublin") ?? .gmt

    private func components(_ date: Date?) -> DateComponents? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.dublin
        return date.map { calendar.dateComponents([.year, .month, .day, .hour, .minute], from: $0) }
    }

    @Test
    func `given a whole day when the due date is read then it is that day's midnight`() {
        let parsed = components(TodoistDueDate.parse("2026-12-24", timeZone: Self.dublin))

        #expect(parsed == DateComponents(year: 2026, month: 12, day: 24, hour: 0, minute: 0))
    }

    @Test
    func `given a floating time when the due date is read then it is that clock time here`() {
        let parsed = components(TodoistDueDate.parse("2026-12-24T16:30:00", timeZone: Self.dublin))

        #expect(parsed == DateComponents(year: 2026, month: 12, day: 24, hour: 16, minute: 30))
    }

    @Test
    func `given a fixed UTC time when the due date is read then it is that moment`() {
        let parsed = TodoistDueDate.parse("2026-12-24T16:30:00Z", timeZone: Self.dublin)

        #expect(parsed == Date(timeIntervalSince1970: 1_798_129_800))
    }

    @Test(arguments: ["", "tomorrow", "2026-13-40", "2026-12-24T16"])
    func `given text that is not a date when the due date is read then there is none`(text: String) {
        #expect(TodoistDueDate.parse(text) == nil)
    }
}
