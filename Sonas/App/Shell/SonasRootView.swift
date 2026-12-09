import SwiftUI

// MARK: - SonasRootView

/// The app's one root view on iPhone, iPad and Mac. It owns the five view models and the selected
/// section, and picks the navigation container from the size classes (`RootLayout`).
///
/// Owning the state here, above the layout switch, means rotating a large iPhone, resizing an iPad
/// window in Split View or Stage Manager, or crossing the compact/regular boundary keeps every view
/// model, service and the selected section instead of rebuilding them.
struct SonasRootView: View {
    /// Offline status for the shell's banner (Mac), or nil to show none.
    var offline: OfflineStatus?

    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Environment(\.verticalSizeClass) private var vSizeClass
    @SceneStorage("selectedSection") private var selectedSection: AppSection?

    @State private var dashboardVM = DashboardViewModel.makeDefault()
    @State private var weatherVM = WeatherViewModel.makeDefault()
    @State private var tasksVM = TasksViewModel.makeDefault()
    @State private var photoVM = PhotoViewModel.makeDefault()
    @State private var nowPlayingVM = NowPlayingViewModel.makeDefault()

    private var layout: RootLayout {
        #if os(macOS)
            // Mac windows have no size classes (nil) and are always a regular canvas.
            .split
        #else
            RootLayout(horizontal: hSizeClass, vertical: vSizeClass)
        #endif
    }

    /// The phone stack's path, kept in step with the selected section.
    private var stackPath: Binding<[AppSection]> {
        Binding(
            get: { RootLayout.stackPath(for: selectedSection) },
            set: { selectedSection = RootLayout.selection(forStackPath: $0) }
        )
    }

    var body: some View {
        Group {
            switch layout {
            case .split:
                SonasShell(
                    offline: offline,
                    selectedSection: $selectedSection,
                    dashboardVM: dashboardVM,
                    weatherVM: weatherVM,
                    tasksVM: tasksVM,
                    photoVM: photoVM,
                    nowPlayingVM: nowPlayingVM
                )
            case .stack:
                DashboardView(
                    viewModel: dashboardVM,
                    weatherVM: weatherVM,
                    tasksVM: tasksVM,
                    photoVM: photoVM,
                    nowPlayingVM: nowPlayingVM,
                    stackPath: stackPath
                )
            }
        }
        .syncsToWatch(locationVM: dashboardVM.locationVM, eventsVM: dashboardVM.eventsVM, weatherVM: weatherVM)
    }
}
