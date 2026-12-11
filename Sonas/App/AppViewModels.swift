import Foundation

// MARK: - AppViewModels

/// The view models every section shares. `SonasRootView` makes its own by default, so a window on iPhone
/// or iPad is unchanged. On Mac the app makes one set and hands it to both the dashboard window and the
/// Settings window, which have to show the same Todoist, Calendar and Photos state.
@MainActor
final class AppViewModels {
    let dashboard = DashboardViewModel.makeDefault()
    let weather = WeatherViewModel.makeDefault()
    let tasks = TasksViewModel.makeDefault()
    let photo = PhotoViewModel.makeDefault()
    let nowPlaying = NowPlayingViewModel.makeDefault()
}
