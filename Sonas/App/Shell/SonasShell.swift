import SwiftUI

// MARK: - SonasShell

/// The navigation shell shared by iPad and Mac: a sidebar of sections and a detail column.
///
/// Both platforms previously carried near-identical copies of this view (and of the sidebar). The
/// only platform differences are passed in: `offline` (Mac tracks reachability) and the window
/// frame the Mac wrapper applies.
///
/// Behaviour:
/// - The Dashboard shows every panel as a compact card; any other section shows that panel alone
///   in `.expanded` density (all events, taller photo/task areas) at a comfortable reading width.
/// - Settings is a real sidebar section (⌘,) rather than a sheet that hid behind a bottom button.
/// - ⌘R refreshes everything, whichever section is showing.
struct SonasShell: View {
    /// Offline status to show as a banner, or nil to show none.
    var offline: OfflineStatus?

    @SceneStorage("selectedSection") private var selectedSection: AppSection?
    @State private var config = AppConfiguration.shared

    // Shared ViewModels so every section sees the same state.
    @State private var dashboardVM = DashboardViewModel.makeDefault()
    @State private var weatherVM = WeatherViewModel.makeDefault()
    @State private var tasksVM = TasksViewModel.makeDefault()
    @State private var photoVM = PhotoViewModel.makeDefault()
    @State private var jamVM = JamViewModel.makeDefault()

    private var section: AppSection {
        selectedSection ?? .dashboard
    }

    /// "Always-on display" is an iPad-only setting; Mac windows never use it.
    private var alwaysOn: Bool {
        #if os(iOS)
            config.alwaysOnDisplay
        #else
            false
        #endif
    }

    var body: some View {
        NavigationSplitView {
            SonasSidebar(selection: $selectedSection)
        } detail: {
            NavigationStack {
                detailView(for: section)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if let offline {
                            OfflineBanner(status: offline)
                        }
                    }
            }
        }
        .tint(Color.accent)
        .syncsToWatch(locationVM: dashboardVM.locationVM, eventsVM: dashboardVM.eventsVM, weatherVM: weatherVM)
        // Wall-mounted iPad: screen stays on, so shift + ambient animation protect it from burn-in.
        .burnInProtected(photoVM: photoVM, enabled: alwaysOn, activity: AnyHashable(section.rawValue))
        .onAppear {
            if selectedSection == nil { selectedSection = .dashboard }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sonasNavigationRequested)) { notification in
            if let target = notification.object as? AppSection { selectedSection = target }
        }
        .onReceive(NotificationCenter.default.publisher(for: .sonasSettingsRequested)) { _ in
            selectedSection = .settings
        }
        .onReceive(NotificationCenter.default.publisher(for: .sonasRefreshRequested)) { _ in
            // The dashboard handles its own refresh; other sections would otherwise ignore ⌘R.
            guard section != .dashboard else { return }
            Task { await refreshAll() }
        }
    }

    // MARK: Detail

    @ViewBuilder
    private func detailView(for section: AppSection) -> some View {
        switch section {
        case .dashboard:
            DashboardView(
                viewModel: dashboardVM,
                weatherVM: weatherVM,
                tasksVM: tasksVM,
                photoVM: photoVM,
                jamVM: jamVM
            )
        case .settings:
            SettingsView(
                tasksVM: tasksVM,
                eventsVM: dashboardVM.eventsVM,
                jamVM: jamVM,
                photoVM: photoVM,
                embedded: true
            )
            .background(Color.dashboardBackground.ignoresSafeArea())
        case .location:
            panelDetail(section) { LocationPanelView(viewModel: dashboardVM.locationVM) }
        case .calendar:
            panelDetail(section) { EventsPanelView(viewModel: dashboardVM.eventsVM) }
        case .weather:
            panelDetail(section) { WeatherPanelView(viewModel: weatherVM) }
        case .tasks:
            panelDetail(section) { TasksPanelView(viewModel: tasksVM) }
        case .photos:
            panelDetail(section) { PhotoGalleryView(viewModel: photoVM) }
        case .jam:
            panelDetail(section) { JamPanelView(viewModel: jamVM) }
        }
    }

    /// A single panel, expanded, centred at a readable width.
    private func panelDetail(_ section: AppSection, @ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            content()
                .environment(\.panelDensity, .expanded)
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
                .padding(Layout.spacingL)
        }
        .navigationTitle(section.title)
        #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await refreshAll() }
                    } label: {
                        Label("Refresh", systemImage: Icon.refresh)
                    }
                    .help("Refresh all data")
                    .accessibilityInfo("Refresh", hint: "Reload data for every panel")
                }
            }
            .background(Color.dashboardBackground.ignoresSafeArea())
    }

    private func refreshAll() async {
        async let dashboard: () = dashboardVM.refreshAll()
        async let weather: () = weatherVM.refresh()
        async let tasks: () = tasksVM.refresh()
        async let photos: () = photoVM.reload()
        _ = await (dashboard, weather, tasks, photos)
    }
}

// MARK: - SonasSidebar

/// Sidebar list: the panel sections, then Settings in its own group.
struct SonasSidebar: View {
    @Binding var selection: AppSection?
    #if os(iOS)
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        /// iPadOS's default sidebar (about 320 pt) hyphenates "Dashboard" and "Location" mid-word at
        /// accessibility text sizes; widen it only then, so the usual layout is unchanged.
        private var sidebarWidth: CGFloat {
            dynamicTypeSize.isAccessibilitySize ? 440 : 320
        }
    #endif

    var body: some View {
        List(selection: $selection) {
            Section {
                ForEach(AppSection.allCases.filter { $0 != .settings }) { section in
                    row(for: section)
                }
            }
            Section {
                row(for: .settings)
            }
        }
        .accessibilityIdentifier("Sidebar")
        .listStyle(.sidebar)
        .navigationTitle("Sonas")
        #if os(macOS)
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 280)
        #elseif os(iOS)
            .navigationSplitViewColumnWidth(sidebarWidth)
        #endif
    }

    private func row(for section: AppSection) -> some View {
        NavigationLink(value: section) {
            Label(section.title, systemImage: section.systemImage)
        }
    }
}

// MARK: - OfflineStatus / OfflineBanner

/// What the offline banner needs to know.
struct OfflineStatus: Equatable {
    let lastUpdated: Date?
}

/// Slim banner shown under the toolbar when the device is offline. Uses the palette's error
/// colour with `onStatusFill` text (AA in both themes) instead of a hard-coded yellow.
struct OfflineBanner: View {
    let status: OfflineStatus

    var body: some View {
        HStack(spacing: Layout.spacingS) {
            Image(systemName: Icon.offline)
                .accessibilityHidden(true)
            let since = status.lastUpdated?.formatted(.relative(presentation: .named)) ?? "unknown"
            Text("Offline — last updated \(since)")
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(Color.onStatusFill)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Layout.spacingXS + 2)
        .background(Color.errorRed)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("OfflineBanner")
    }
}
