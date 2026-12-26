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
///
/// `SonasRootView` owns the selection and the view models, so they outlive this view when the
/// layout switches to the phone stack and back.
struct SonasShell: View {
    /// Offline status to show as a banner, or nil to show none.
    var offline: OfflineStatus?
    @Binding var selectedSection: AppSection?

    // Shared ViewModels so every section sees the same state.
    let dashboardVM: DashboardViewModel
    let weatherVM: WeatherViewModel
    let tasksVM: TasksViewModel
    let photoVM: PhotoViewModel
    let nowPlayingVM: NowPlayingViewModel

    /// Refreshes every panel (owned by `SonasRootView`, which owns the view models).
    let refreshAll: () async -> Void

    @State private var config = AppConfiguration.shared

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
        // Wall-mounted iPad: screen stays on, so shift + ambient animation protect it from burn-in.
        .burnInProtected(photoVM: photoVM, enabled: alwaysOn, activity: AnyHashable(section.rawValue))
        .onAppear {
            if selectedSection == nil { selectedSection = .dashboard }
        }
        // Posted by the Mac's menu commands and clicked notifications (one window there). On iPhone and iPad the
        // commands go to the focused window through `SonasSceneCommands`, which `SonasRootView` publishes.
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
                nowPlayingVM: nowPlayingVM,
                stackPath: nil,
                refreshAll: refreshAll
            )
            .toolbar { refreshToolbarItem }
        case .settings:
            SettingsView(
                tasksVM: tasksVM,
                eventsVM: dashboardVM.eventsVM,
                nowPlayingVM: nowPlayingVM,
                photoVM: photoVM,
                embedded: true
            )
            .background(Color.detailCanvas.ignoresSafeArea())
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
        case .nowPlaying:
            panelDetail(section) { NowPlayingPanelView(viewModel: nowPlayingVM) }
        }
    }

    /// A single panel, expanded, centred at a readable width.
    private func panelDetail(_ section: AppSection, @ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            content()
                .environment(\.panelDensity, .expanded)
                .environment(\.panelResizeKey, "detail.\(section.title)")
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
                .padding(Layout.spacingL)
        }
        .navigationTitle(section.title)
        #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar { refreshToolbarItem }
            .background(Color.detailCanvas.ignoresSafeArea())
    }

    /// The Refresh button every section in the detail column shows, the dashboard included.
    @ToolbarContentBuilder
    private var refreshToolbarItem: some ToolbarContent {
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
            #if !os(macOS)
                // The Mac opens Settings in its own window (⌘,).
                Section {
                    row(for: .settings)
                }
            #endif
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
            #if os(iOS)
                // Tinted like iPadOS Settings. The Mac keeps the system accent in its sidebar.
                Label {
                    Text(section.title)
                } icon: {
                    Image(systemName: section.systemImage).foregroundStyle(section.tint)
                }
            #else
                Label(section.title, systemImage: section.systemImage)
            #endif
        }
    }
}

// MARK: - OfflineStatus / OfflineBanner

/// What the offline banner needs to know.
struct OfflineStatus: Equatable {
    let lastUpdated: Date?
}

/// Slim banner shown under the toolbar when the device is offline. Being offline is a warning, not
/// an error, so it matches the panels' stale-data badge (material, neutral text) instead of a solid
/// red bar. The age counts up on its own; with no known time it says only "Offline".
struct OfflineBanner: View {
    let status: OfflineStatus

    var body: some View {
        HStack(spacing: Layout.spacingS) {
            Image(systemName: Icon.offline)
                .foregroundStyle(Color.secondaryLabel)
                .accessibilityHidden(true)
            if let lastUpdated = status.lastUpdated {
                Text("Offline — last updated \(lastUpdated, style: .relative) ago")
            } else {
                Text("Offline")
            }
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(Color.panelForeground)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Layout.spacingXS + 2)
        .background(.regularMaterial)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("OfflineBanner")
    }
}
