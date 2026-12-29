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
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
        @Environment(\.openSettings) private var openSettingsWindow
    #endif
    @SceneStorage("selectedSection") private var selectedSection: AppSection?

    @State private var models: AppViewModels

    init(offline: OfflineStatus? = nil, models: AppViewModels = AppViewModels()) {
        self.offline = offline
        _models = State(initialValue: models)
    }

    private var dashboardVM: DashboardViewModel {
        models.dashboard
    }

    private var weatherVM: WeatherViewModel {
        models.weather
    }

    private var tasksVM: TasksViewModel {
        models.tasks
    }

    private var photoVM: PhotoViewModel {
        models.photo
    }

    private var nowPlayingVM: NowPlayingViewModel {
        models.nowPlaying
    }

    /// Changes whenever the home place does (`AppConfiguration` is observable, so reading it here tracks it).
    private var homePlaceKey: String {
        AppConfiguration.shared.homeLocation.map { "\($0.latitude),\($0.longitude)" } ?? ""
    }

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

    /// The Mac opens Settings in its own window; iPhone and iPad have it inside the app.
    private var hasSettingsWindow: Bool {
        #if os(macOS)
            true
        #else
            false
        #endif
    }

    /// iPhone shows Settings as a sheet over the dashboard, iPad selects the Settings section, and the Mac
    /// opens its Settings window.
    private func openSettings() {
        #if os(macOS)
            openSettingsWindow()
        #else
            switch layout {
            case .split: selectedSection = .settings
            case .stack: dashboardVM.showSettings()
            }
        #endif
    }

    /// One refresh for every panel, shared by pull-to-refresh, the toolbar button and ⌘R.
    private func refreshEverything() async {
        await dashboardVM.refreshEverything(
            weather: weatherVM, tasks: tasksVM, photos: photoVM, nowPlaying: nowPlayingVM
        )
    }

    /// What the keyboard commands (⌘1 to ⌘7, ⌘, and ⌘R) do in this window. Published for the focused window
    /// only, so on an iPad with two Sonas windows a command no longer acts on both.
    private var sceneCommands: SonasSceneCommands {
        SonasSceneCommands(
            navigate: { section in selectedSection = section },
            openSettings: { openSettings() },
            refreshAll: { Task { await refreshEverything() } }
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
                    nowPlayingVM: nowPlayingVM,
                    refreshAll: refreshEverything
                )
            case .stack:
                DashboardView(
                    viewModel: dashboardVM,
                    weatherVM: weatherVM,
                    tasksVM: tasksVM,
                    photoVM: photoVM,
                    nowPlayingVM: nowPlayingVM,
                    stackPath: stackPath,
                    refreshAll: refreshEverything
                )
            }
        }
        .environment(\.openSonasSettings, OpenSettingsAction(id: layout) { openSettings() })
        .focusedSceneValue(\.sonasSceneCommands, sceneCommands)
        // Settings has its own window on the Mac, so the dashboard window never selects it. This covers a
        // selection saved before that, and the shell's own handler for the Settings request.
        .onChange(of: selectedSection, initial: true) { _, section in
            if hasSettingsWindow, section == .settings { selectedSection = .dashboard }
        }
        .syncsToWatch(locationVM: dashboardVM.locationVM, eventsVM: dashboardVM.eventsVM, weatherVM: weatherVM)
        // Pick up a home place chosen on another device (it syncs through the shared keychain).
        .task { AppConfiguration.shared.adoptSyncedHomePlace() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { AppConfiguration.shared.adoptSyncedHomePlace() }
        }
        .flushesTasksInBackground(tasksVM)
        // The Mac's menu commands and clicked notifications post these (it has one window). iPhone and iPad
        // commands use `sceneCommands` instead. The split layout's shell handles its own.
        .onReceive(NotificationCenter.default.publisher(for: .sonasNavigationRequested)) { notification in
            guard layout == .stack, let target = notification.object as? AppSection else { return }
            selectedSection = target
        }
        .onReceive(NotificationCenter.default.publisher(for: .sonasSettingsRequested)) { _ in
            if layout == .stack { openSettings() }
        }
        // Load the weather as soon as a place is chosen, not after a relaunch.
        .onChange(of: homePlaceKey) { _, _ in
            Task { await weatherVM.refresh() }
        }
    }
}
