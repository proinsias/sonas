import Foundation

// MARK: - TaskProject

struct TaskProject: Identifiable, Hashable {
    let id: String
    let name: String
    /// Position in the Todoist sidebar, when the API gave one.
    var order: Int?
}

// MARK: - TodoTask

/// A single Todoist task from a family project.
struct TodoTask: Identifiable, Equatable {
    let id: String
    let content: String
    let description: String
    let projectID: String
    let projectName: String
    let due: TaskDue?
    let priority: TaskPriority
    let isCompleted: Bool
    /// True while an optimistic completion API call is in flight
    let isCompleting: Bool
    let createdAt: Date?
    let orderIndex: Int // For stable list ordering within a project
}

// MARK: - TaskDue

struct TaskDue: Equatable {
    let date: Date?
    let string: String // Human-readable from Todoist (e.g., "tomorrow", "every Monday")
    let isRecurring: Bool

    /// True when the due date is on an earlier day than `now`. Compared by day, so a task due earlier today
    /// is not overdue.
    func isOverdue(now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let date else { return false }
        return calendar.startOfDay(for: date) < calendar.startOfDay(for: now)
    }
}

// MARK: - TaskPriority

enum TaskPriority: Int, CaseIterable, Equatable, Comparable {
    case normal = 1
    case medium = 2
    case high = 3
    case urgent = 4

    static func < (lhs: TaskPriority, rhs: TaskPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .normal: "Normal"
        case .medium: "Medium"
        case .high: "High"
        case .urgent: "Urgent"
        }
    }

    /// Todoist API priority value → TaskPriority (Todoist uses 4 for urgent, 1 for normal)
    init(todoistPriority: Int) {
        self = TaskPriority(rawValue: todoistPriority) ?? .normal
    }
}

// MARK: - Loading placeholders

extension TodoTask {
    /// Stand-in tasks for a loading skeleton, all in one project; the first has a due date so the two-line row
    /// height is drawn.
    static func placeholders(count: Int) -> [TodoTask] {
        (0 ..< count).map { index in
            TodoTask(
                id: "placeholder-\(index)",
                content: "Placeholder task title",
                description: "",
                projectID: "placeholder",
                projectName: "Placeholder",
                due: index == 0 ? TaskDue(date: nil, string: "Today", isRecurring: false) : nil,
                priority: .normal,
                isCompleted: false,
                isCompleting: false,
                createdAt: nil,
                orderIndex: index
            )
        }
    }
}
