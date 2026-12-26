import SwiftUI
#if os(iOS)
    import UIKit
#endif

// MARK: - FlushesTasksInBackground

/// Sends a task completion that is still waiting out its undo window when the app goes to the background.
/// Apply it once per app root, not per panel: the Tasks card may be off screen when the app backgrounds.
///
/// On iPhone and iPad it asks the system for background time, so the request can finish before the app
/// is suspended. It can't help when the app is force-quit from the app switcher: the app is then not told.
private struct FlushesTasksInBackground: ViewModifier {
    let viewModel: TasksViewModel
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase) { _, phase in
            if phase == .background {
                #if os(iOS)
                    let backgroundTime = BackgroundTime(name: "Send task completion")
                    Task {
                        await viewModel.flushPendingCompletion()
                        backgroundTime.end()
                    }
                #else
                    Task { await viewModel.flushPendingCompletion() }
                #endif
            }
        }
    }
}

#if os(iOS)
    /// Background time from the system for one piece of work, ended when the work is done or when the time
    /// runs out, whichever comes first. Without the expiration handler, work that outlived the time would get
    /// the app terminated.
    @MainActor
    private final class BackgroundTime {
        private var identifier: UIBackgroundTaskIdentifier = .invalid

        init(name: String) {
            identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
                self?.end()
            }
        }

        /// Safe to call more than once.
        func end() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
    }
#endif

extension View {
    func flushesTasksInBackground(_ viewModel: TasksViewModel) -> some View {
        modifier(FlushesTasksInBackground(viewModel: viewModel))
    }
}
