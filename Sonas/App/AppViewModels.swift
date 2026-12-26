import Foundation

// MARK: - AppViewModels

/// The view models every section shares. `SonasRootView` makes its own by default, so a window on iPhone
/// or iPad is unchanged. On Mac the app makes one set and hands it to both the dashboard window and the
/// Settings window, which have to show the same Todoist, Calendar and Photos state.
///
/// Each view model is made on first use. `SonasRootView()`'s default argument builds a set every time the
/// view is initialised (on iOS that is each time `SonasApp.body` runs, as on every scene-phase change) and
/// `@State` keeps only the first; the rest are never read. Made eagerly, each of those built an
/// `EKEventStore`, a `CLLocationManager` and several keychain reads on the main thread, then threw them away.
/// Lazy, a discarded set costs nothing, and each window still gets its own.
@MainActor
final class AppViewModels {
    private(set) lazy var dashboard = DashboardViewModel.makeDefault()
    private(set) lazy var weather = WeatherViewModel.makeDefault()
    private(set) lazy var photo = PhotoViewModel.makeDefault()
    private(set) lazy var nowPlaying = NowPlayingViewModel.makeDefault()

    /// Made on first use, like the others; kept by hand so `existingTasks` can tell whether it has been.
    private var madeTasks: TasksViewModel?

    var tasks: TasksViewModel {
        if let madeTasks { return madeTasks }
        let tasks = TasksViewModel.makeDefault()
        madeTasks = tasks
        return tasks
    }

    /// The tasks view model if something has used it already, else nil. Quitting the Mac app reads this to
    /// send a completion still in its undo window, without building a view model just to find none.
    var existingTasks: TasksViewModel? {
        madeTasks
    }
}
