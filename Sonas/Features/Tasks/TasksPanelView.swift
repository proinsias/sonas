import SwiftUI

// MARK: - TasksPanelView (T058)

struct TasksPanelView: View {
    @State var viewModel: TasksViewModel
    @Environment(\.panelDensity) private var density
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Tasks shown on a dashboard card; the detail screen shows all of them.
    private static let compactLimit = 4

    var body: some View {
        PanelView(title: "Tasks", icon: Icon.tasks, tint: AppSection.tasks.tint, lastUpdated: viewModel.lastUpdated) {
            content
                .panelContentFrame(expandedScale: 2.6)
        }
        .task { await viewModel.start() }
        .onDisappear { viewModel.stop() }
        .overlay(alignment: .bottom) { toast }
        .animation(.easeInOut(duration: 0.2), value: viewModel.completionErrorToast)
        .animation(.easeInOut(duration: 0.2), value: viewModel.pendingUndo?.id)
        .completionFeedback(completed: viewModel.pendingUndo?.id, failure: viewModel.completionErrorToast)
    }

    @ViewBuilder
    private var toast: some View {
        if let task = viewModel.pendingUndo {
            ToastView(
                message: "Completed \u{201C}\(task.content)\u{201D}",
                actionTitle: "Undo",
                style: .info
            ) { viewModel.undoCompletion() }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .padding(.bottom, 8)
        } else if let message = viewModel.completionErrorToast {
            ToastView(message: message, actionTitle: "Dismiss", style: .error) { viewModel.dismissToast() }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .padding(.bottom, 8)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !viewModel.isConnected {
            connectPrompt
        } else if viewModel.isLoading, viewModel.tasksByProject.isEmpty {
            skeleton
        } else if let error = viewModel.error {
            ErrorStateView(error: error) { Task { await viewModel.refresh() } }
        } else if viewModel.tasksByProject.isEmpty {
            emptyState
        } else {
            taskList
                .staleDataBadge(isStale: viewModel.liveDataFailed, lastUpdated: viewModel.lastUpdated) {
                    Task { await viewModel.refresh() }
                }
        }
    }

    /// The loading state is the real rows, built from stand-in tasks, so nothing shifts when data arrives.
    private var skeleton: some View {
        let tasks = TodoTask.placeholders(count: 3)
        return sectionStack(([TaskSection(project: "Placeholder", tasks: tasks)], 0))
            .skeleton(panelName: "Tasks")
    }

    // MARK: - Task list grouped by project

    @ViewBuilder
    private var taskList: some View {
        if density == .expanded {
            RefreshableScrollView { await viewModel.refresh() } content: {
                sectionStack(viewModel.sections())
            }
        } else {
            // A card on the dashboard: a short list, not a scroll view inside the dashboard's scroll view.
            let shown = viewModel.sections(limit: Self.compactLimit)
            VStack(alignment: .leading, spacing: 8) {
                sectionStack(shown)
                if shown.hidden > 0 {
                    Text("+\(shown.hidden) more")
                        .font(.caption)
                        .foregroundStyle(Color.secondaryLabel)
                        .numericTransition(value: shown.hidden)
                        .accessibilityLabel("\(shown.hidden) more tasks")
                }
            }
        }
    }

    private func sectionStack(_ shown: (sections: [TaskSection], hidden: Int)) -> some View {
        let ids = shown.sections.flatMap { $0.tasks.map(\.id) }
        return LazyVStack(alignment: .leading, spacing: 16) {
            ForEach(shown.sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(section.project)
                        .font(.sectionHeader)
                        .foregroundStyle(Color.secondaryLabel)

                    ForEach(section.tasks) { task in
                        TaskRow(task: task) {
                            Task { await viewModel.completeTask(task) }
                        }
                    }
                }
            }
        }
        // The row slides out when it is completed, and back in if the completion fails or is undone.
        .animation(reduceMotion ? nil : .snappy, value: ids)
    }

    // MARK: - Empty / connect states

    private var emptyState: some View {
        EmptyStateView("All Done", systemImage: "checkmark.seal", message: "No open tasks.")
            .accessibilityElement(children: .combine)
    }

    private var connectPrompt: some View {
        EmptyStateView("Connect Todoist", systemImage: Icon.connect, message: "Add your API token in Settings.") {
            OpenSettingsButton()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Connect Todoist: Add your API token in Settings")
    }
}

// MARK: - TaskRow

private struct TaskRow: View {
    let task: TodoTask
    let onComplete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onComplete) {
                Image(systemName: task.isCompleting ? "circle.dashed" : Icon.incomplete)
                    .font(.title3)
                    .foregroundStyle(Color.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(task.isCompleting)
            .accessibilityInfo("Mark '\(task.content)' complete", hint: "Removes task from the list")

            VStack(alignment: .leading, spacing: 2) {
                Text(task.content)
                    .font(.body)
                    .foregroundStyle(Color.panelForeground)
                    .strikethrough(task.isCompleting)

                if let due = task.due {
                    let overdue = due.isOverdue()
                    Text(due.string)
                        .font(.caption)
                        .foregroundStyle(overdue ? Color.errorRed : Color.secondaryLabel)
                        .accessibilityLabel(overdue ? "Overdue, \(due.string)" : due.string)
                }
            }

            Spacer()

            if task.priority >= .high {
                // The flag's shape (filled or outline) carries the level as well as its colour.
                Image(systemName: task.priority == .urgent ? "flag.fill" : "flag")
                    .font(.caption)
                    .foregroundStyle(task.priority == .urgent ? Color.errorRed : Color.accent)
                    .accessibilityLabel("\(task.priority.label) priority")
            }
        }
    }
}

// MARK: - ToastView

private struct ToastView: View {
    enum Style { case info, error }

    let message: String
    let actionTitle: String
    let style: Style
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            switch style {
            case .info:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.accent)
                    .symbolBounceOnAppear()
                    .accessibilityHidden(true)
            case .error:
                Image(systemName: Icon.error)
                    .foregroundStyle(Color.errorRed)
                    .accessibilityHidden(true)
            }
            Text(message)
                .font(.caption)
                .foregroundStyle(Color.panelForeground)
                .lineLimit(2)
            Spacer()
            Button(actionTitle, action: action)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.panelForeground)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .sonasGlassCapsule()
        .padding(.horizontal, 16)
    }
}

// MARK: - Completion feedback

private extension View {
    /// A success tap when a completion starts (the undo toast appears) and an error tap when it fails.
    /// Apple TV has no haptics.
    @ViewBuilder
    func completionFeedback(completed: String?, failure: String?) -> some View {
        #if os(tvOS)
            self
        #else
            sensoryFeedback(.success, trigger: completed) { _, new in new != nil }
                .sensoryFeedback(.error, trigger: failure) { _, new in new != nil }
        #endif
    }
}
