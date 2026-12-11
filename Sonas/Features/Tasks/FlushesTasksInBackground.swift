import SwiftUI

// MARK: - FlushesTasksInBackground

/// Sends a task completion that is still waiting out its undo window when the app goes to the background.
/// Apply it once per app root, not per panel: the Tasks card may be off screen when the app backgrounds.
private struct FlushesTasksInBackground: ViewModifier {
    let viewModel: TasksViewModel
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase) { _, phase in
            if phase == .background {
                Task { await viewModel.flushPendingCompletion() }
            }
        }
    }
}

extension View {
    func flushesTasksInBackground(_ viewModel: TasksViewModel) -> some View {
        modifier(FlushesTasksInBackground(viewModel: viewModel))
    }
}
