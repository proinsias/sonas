import Foundation

// MARK: - Display

extension TasksViewModel {
    /// Project names that have tasks, in Todoist's order.
    var orderedProjects: [String] {
        projectOrder.filter { tasksByProject[$0] != nil }
    }

    /// The tab in effect: the chosen project, or nil ("All") when none is chosen or its last task was completed.
    var activeProject: String? {
        selectedProject.flatMap { orderedProjects.contains($0) ? $0 : nil }
    }

    /// Tabs are only useful when there is more than one project to switch between.
    var showsProjectTabs: Bool {
        orderedProjects.count > 1
    }

    /// The projects on show: just the active tab's project, or all of them on the "All" tab.
    var visibleProjects: [String] {
        activeProject.map { [$0] } ?? orderedProjects
    }

    /// The tasks in display order, capped at `limit` when given; `hidden` counts what the cap left out.
    func sections(limit: Int? = nil) -> (sections: [TaskSection], hidden: Int) {
        var remaining = limit ?? .max
        var result: [TaskSection] = []
        for project in visibleProjects where remaining > 0 {
            let tasks = Array((tasksByProject[project] ?? []).prefix(remaining))
            remaining -= tasks.count
            result.append(TaskSection(project: project, tasks: tasks))
        }
        let total = visibleProjects.reduce(0) { $0 + (tasksByProject[$1]?.count ?? 0) }
        return (result, max(0, total - result.reduce(0) { $0 + $1.tasks.count }))
    }
}
