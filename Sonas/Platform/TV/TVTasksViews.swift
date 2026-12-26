import SwiftUI

// MARK: - Shared ordering

extension TasksViewModel {
    /// All open tasks flattened, most urgent first, then Todoist's own order.
    var flattenedTasks: [TodoTask] {
        tasksByProject.values
            .flatMap(\.self)
            .sorted { lhs, rhs in
                lhs.priority == rhs.priority ? lhs.orderIndex < rhs.orderIndex : lhs.priority > rhs.priority
            }
    }
}

// MARK: - TVTasksPanel (home tile)

struct TVTasksPanel: View {
    let vm: TasksViewModel

    private static let maxRows = 3

    var body: some View {
        TVTile(
            title: "Tasks",
            icon: Icon.tasks,
            tint: AppSection.tasks.tint,
            // liveDataFailed: cached tasks are on screen and the live fetch failed (error stays nil then).
            staleSince: vm.liveDataFailed || vm.error != nil ? vm.lastUpdated : nil
        ) {
            if !vm.isConnected {
                TVPlaceholder(icon: Icon.connect, message: "Select to connect Todoist")
            } else if vm.isLoading, vm.flattenedTasks.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = vm.error, vm.flattenedTasks.isEmpty {
                TVPlaceholder(icon: Icon.error, message: error.title)
            } else if vm.flattenedTasks.isEmpty {
                TVPlaceholder(icon: "checkmark.seal", message: "All done")
            } else {
                let tasks = vm.flattenedTasks
                VStack(alignment: .leading, spacing: Layout.spacingM) {
                    ForEach(tasks.prefix(Self.maxRows)) { task in
                        HStack(spacing: Layout.spacingM) {
                            Image(systemName: Icon.incomplete)
                                .foregroundStyle(task.priority >= .high ? Color.errorRed : Color.accent)
                                .accessibilityHidden(true)
                            Text(task.content)
                                .font(.rowTitle)
                                .foregroundStyle(Color.panelForeground)
                                .lineLimit(1)
                            Spacer(minLength: Layout.spacingS)
                            if let due = task.due {
                                Text(due.string)
                                    .font(.rowDetail)
                                    .foregroundStyle(Color.secondaryLabel)
                                    .lineLimit(1)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if tasks.count > Self.maxRows {
                        Text("+\(tasks.count - Self.maxRows) more")
                            .font(.timestamp)
                            .foregroundStyle(Color.secondaryLabel)
                            .numericTransition(value: tasks.count)
                    }
                }
            }
        }
    }
}

// MARK: - TVUndoToast

private struct TVUndoToast: View {
    let task: TodoTask
    let undo: () -> Void

    var body: some View {
        HStack(spacing: Layout.spacingM) {
            Image(systemName: "checkmark.circle.fill")
                .symbolBounceOnAppear()
                .accessibilityHidden(true)
            Text("Completed \u{201C}\(task.content)\u{201D}")
                .font(.callout.weight(.medium))
                .lineLimit(1)
            Button("Undo", action: undo)
                .accessibilityInfo("Undo", hint: "Puts the task back on the list")
        }
        .padding(Layout.spacingM)
        .sonasGlassCapsule()
        .padding(Layout.spacingL)
    }
}

// MARK: - TVTasksDetailView

/// Full task list. Selecting a task completes it (optimistically, with rollback on failure).
/// When Todoist isn't connected, shows a token form as a fallback to iCloud Keychain sync.
struct TVTasksDetailView: View {
    let vm: TasksViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if vm.isConnected {
                taskList
            } else {
                TVTodoistConnectView(vm: vm)
            }
        }
        .overlay(alignment: .bottom) {
            if let task = vm.pendingUndo {
                TVUndoToast(task: task) { vm.undoCompletion() }
            } else if let toast = vm.completionErrorToast {
                Label {
                    Text(toast)
                } icon: {
                    Image(systemName: Icon.error)
                        .foregroundStyle(Color.errorRed)
                }
                .font(.callout.weight(.medium))
                .foregroundStyle(Color.panelForeground)
                .padding(Layout.spacingM)
                .sonasGlassCapsule()
                .padding(Layout.spacingL)
                .task {
                    try? await Task.sleep(for: .seconds(4))
                    vm.dismissToast()
                }
            }
        }
    }

    @ViewBuilder
    private var taskList: some View {
        if vm.flattenedTasks.isEmpty {
            TVPlaceholder(icon: "checkmark.seal", message: "All done — nothing left to do")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Layout.spacingL) {
                    if vm.showsProjectTabs { projectTabs }
                    ForEach(vm.visibleProjects, id: \.self) { project in
                        VStack(alignment: .leading, spacing: Layout.spacingS) {
                            Text(project)
                                .font(.headline)
                                .foregroundStyle(Color.secondaryLabel)
                            ForEach(vm.tasksByProject[project] ?? []) { task in
                                Button {
                                    Task { await vm.completeTask(task) }
                                } label: {
                                    TVTaskRow(task: task)
                                }
                                .buttonStyle(TVRowButtonStyle())
                                .accessibilityInfo("Complete \(task.content)", hint: "Marks the task done in Todoist")
                            }
                        }
                    }
                }
                .padding(Layout.screenInsets)
                // The row slides out when it is completed, and back in if the completion fails or is undone.
                .animation(reduceMotion ? nil : .snappy, value: vm.flattenedTasks.map(\.id))
            }
        }
    }
}

extension TVTasksDetailView {
    /// One focusable tab per project, after "All".
    private var projectTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Layout.spacingM) {
                tab("All", project: nil)
                ForEach(vm.orderedProjects, id: \.self) { tab($0, project: $0) }
            }
            .padding(.vertical, Layout.spacingS)
        }
    }

    private func tab(_ title: String, project: String?) -> some View {
        let isSelected = vm.activeProject == project
        return Button(title) { vm.selectProject(project) }
            .buttonBorderShape(.capsule)
            .tint(isSelected ? Color.accent : nil)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityInfo(title, hint: "Shows tasks from \(project ?? "all projects")")
    }
}

private struct TVTaskRow: View {
    let task: TodoTask

    var body: some View {
        HStack(spacing: Layout.spacingM) {
            Image(systemName: task.isCompleting ? "circle.dashed" : Icon.incomplete)
                .font(.title3)
                .foregroundStyle(task.priority >= .high ? Color.errorRed : Color.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.content)
                    .font(.rowTitle)
                    .foregroundStyle(Color.panelForeground)
                    .lineLimit(2)
                if let due = task.due {
                    Text(due.string)
                        .font(.rowDetail)
                        .foregroundStyle(due.isOverdue() ? Color.errorRed : Color.secondaryLabel)
                }
            }
            Spacer()
        }
    }
}

// MARK: - TVTodoistConnectView

/// Fallback sign-in: paste/type a Todoist personal API token. The token normally arrives
/// automatically through iCloud Keychain once it has been entered on the iPhone.
private struct TVTodoistConnectView: View {
    let vm: TasksViewModel
    @State private var token = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?

    var body: some View {
        ContentUnavailableView {
            Label("Connect Todoist", systemImage: Icon.connect)
        } description: {
            Text(
                "Connect Todoist in the Sonas iPhone app and it appears here automatically via iCloud Keychain. "
                    + "Or enter your API token (Todoist > Settings > Integrations > Developer) below."
            )
        } actions: {
            tokenEntry
        }
        .padding(Layout.screenInsets)
    }

    private var tokenEntry: some View {
        VStack(spacing: Layout.spacingL) {
            SecureField("Todoist API token", text: $token)
                .frame(maxWidth: 700)
                .accessibilityIdentifier("TodoistTokenField")

            Button(isConnecting ? "Connecting…" : "Connect") {
                Task { await connect() }
            }
            .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isConnecting)
            .accessibilityIdentifier("TodoistConnectButton")

            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(Color.errorRed)
            }
        }
    }

    private func connect() async {
        isConnecting = true
        errorMessage = nil
        do {
            try await vm.connectTodoist(apiToken: token.trimmingCharacters(in: .whitespacesAndNewlines))
            token = ""
        } catch {
            errorMessage = error.localizedDescription
        }
        isConnecting = false
    }
}
