import SwiftUI

// MARK: - DashboardView (T041 + T093 toolbar button)

// US1: single-column iPhone layout hosting ClockPanelView, LocationPanelView, EventsPanelView.
// Additional panels (Weather T052, Tasks T060, Photos T068, Now Playing T076) are integrated in their
// respective tasks. DashboardView changes MUST be serialised to avoid merge conflicts
// (see tasks.md Notes — T041, T052, T060, T068, T076, T077, T093).

struct DashboardView: View {
    // Owned by `SonasRootView`; passed in so a layout switch never creates fresh ones.
    let viewModel: DashboardViewModel
    let weatherVM: WeatherViewModel
    let tasksVM: TasksViewModel
    let photoVM: PhotoViewModel
    let nowPlayingVM: NowPlayingViewModel

    /// The path of the phone `NavigationStack` this dashboard roots, or nil when `SonasShell`'s split
    /// view hosts it as a detail column (iPad / Mac).
    let stackPath: Binding<[AppSection]>?

    /// Refreshes every panel, not only the two the dashboard view model owns.
    let refreshAll: () async -> Void

    @Environment(\.verticalSizeClass) private var vSizeClass

    /// macOS has no size classes (the environment value is nil there), but a Mac window is always
    /// a regular-height canvas.
    private var isRegularHeight: Bool {
        #if os(macOS)
            true
        #else
            vSizeClass == .regular
        #endif
    }

    /// Cards flow into as many columns as fit (2 on an iPad with the sidebar open, 3-4 on a wide
    /// Mac window) instead of a fixed 3 that squeezed each card to ~220 pt.
    private static let adaptiveColumns = [GridItem(.adaptive(minimum: 340, maximum: 560), spacing: 24, alignment: .top)]

    /// True when `SonasShell`'s split view hosts this dashboard (iPad / Mac). `SonasRootView` decides
    /// that (`RootLayout`); otherwise the dashboard roots the phone NavigationStack.
    private var isHostedByShell: Bool {
        stackPath == nil
    }

    private static let landscapePhoneColumns = [
        GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 16, alignment: .top)
    ]

    var body: some View {
        if isHostedByShell {
            // iPad / Mac: Content is hosted in NavigationSplitView detail column
            dashboardContent
                // Same canvas as SonasShell.panelDetail, so the dashboard matches the other sections.
                .background(Color.dashboardBackground.ignoresSafeArea())
                .navigationTitle("Sonas")
                .onReceive(NotificationCenter.default.publisher(for: .sonasRefreshRequested)) { _ in
                    Task { await refreshAll() }
                }
        } else if let stackPath {
            // iPhone / compact iPad: own NavigationStack. Cards link through to expanded detail screens.
            NavigationStack(path: stackPath) {
                dashboardContent
                    // Inside the stack: on the stack itself, its own system background covers it.
                    .background(Color.dashboardBackground.ignoresSafeArea())
                    .navigationTitle("Sonas")
                    .navigationDestination(for: AppSection.self) { section in
                        phoneDetail(for: section)
                    }
                #if !os(macOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
                    .toolbar {
                        #if !os(macOS)
                            ToolbarItem(placement: .topBarTrailing) {
                                Button {
                                    viewModel.showSettings()
                                } label: {
                                    Image(systemName: Icon.settings)
                                }
                                .accessibilityInfo("Settings", hint: "Open app settings")
                            }
                        #endif
                    }
                    .sheet(isPresented: Binding(
                        get: { viewModel.isShowingSettings },
                        set: { if !$0 { viewModel.hideSettings() } },
                    )) {
                        SettingsView(
                            tasksVM: tasksVM,
                            eventsVM: viewModel.eventsVM,
                            nowPlayingVM: nowPlayingVM,
                            photoVM: photoVM
                        )
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sonasRefreshRequested)) { _ in
                        Task { await refreshAll() }
                    }
            }
        }
    }

    // MARK: - Adaptive layout (T077)

    @ViewBuilder
    private var dashboardContent: some View {
        if isHostedByShell {
            // iPad / Mac — adaptive multi-column grid (research.md §Decision 8)
            wideLayout
        } else if !isRegularHeight {
            // iPhone landscape — adaptive grid (2 columns on most phones)
            twoColumnLayout
        } else {
            // iPhone portrait — single column
            singleColumnLayout
        }
    }

    // MARK: - Adaptive grid (iPad / Mac)

    private var wideLayout: some View {
        RefreshableScrollView {
            await refreshAll()
        } content: {
            LazyVGrid(columns: Self.adaptiveColumns, spacing: 24) {
                ClockPanelView()
                LocationPanelView(viewModel: viewModel.locationVM).accessibilityIdentifier("LocationPanel")
                EventsPanelView(viewModel: viewModel.eventsVM).accessibilityIdentifier("EventsPanel")
                WeatherPanelView(viewModel: weatherVM).accessibilityIdentifier("WeatherPanel")
                PhotoGalleryView(viewModel: photoVM).accessibilityIdentifier("PhotosPanel")
                TasksPanelView(viewModel: tasksVM).accessibilityIdentifier("TasksPanel")
                NowPlayingPanelView(viewModel: nowPlayingVM).accessibilityIdentifier("NowPlayingPanel")
            }
            .padding(16)
        }
    }

    // MARK: - Landscape phone

    private var twoColumnLayout: some View {
        RefreshableScrollView {
            await refreshAll()
        } content: {
            LazyVGrid(columns: Self.landscapePhoneColumns, spacing: 16) {
                phonePanels
            }
            .padding(16)
        }
    }

    // MARK: - Single-column (iPhone portrait — US1)

    private var singleColumnLayout: some View {
        RefreshableScrollView {
            await refreshAll()
        } content: {
            VStack(spacing: 16) {
                phonePanels
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    /// The phone's panel stack, in glance order: hero (time + weather), what's next, where everyone
    /// is, then the longer lists. Each card has a chevron into an expanded detail screen.
    @ViewBuilder
    private var phonePanels: some View {
        NavigationLink(value: AppSection.weather) {
            HomeHeroView(weatherVM: weatherVM)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Open weather")

        EventsPanelView(viewModel: viewModel.eventsVM)
            .wholeCardLink(to: .calendar)
            .accessibilityIdentifier("EventsPanel")

        LocationPanelView(viewModel: viewModel.locationVM)
            .wholeCardLink(to: .location)
            .accessibilityIdentifier("LocationPanel")

        TasksPanelView(viewModel: tasksVM)
            .expandable(to: .tasks)
            .accessibilityIdentifier("TasksPanel")

        WeatherPanelView(viewModel: weatherVM)
            .environment(\.heroShowsCurrentConditions, true)
            .wholeCardLink(to: .weather)
            .accessibilityIdentifier("WeatherPanel")

        PhotoGalleryView(viewModel: photoVM)
            .expandable(to: .photos)
            .accessibilityIdentifier("PhotosPanel")

        NowPlayingPanelView(viewModel: nowPlayingVM)
            .expandable(to: .nowPlaying)
            .accessibilityIdentifier("NowPlayingPanel")
    }

    // MARK: - Phone detail screens

    /// One panel on its own, expanded (every event, taller lists), pushed from a card's chevron.
    @ViewBuilder
    private func phoneDetail(for section: AppSection) -> some View {
        ScrollView {
            Group {
                switch section {
                case .calendar: EventsPanelView(viewModel: viewModel.eventsVM)
                case .location: LocationPanelView(viewModel: viewModel.locationVM)
                case .tasks: TasksPanelView(viewModel: tasksVM)
                case .weather: WeatherPanelView(viewModel: weatherVM)
                case .photos: PhotoGalleryView(viewModel: photoVM)
                case .nowPlaying: NowPlayingPanelView(viewModel: nowPlayingVM)
                case .dashboard, .settings: EmptyView()
                }
            }
            .environment(\.panelDensity, .expanded)
            .padding(16)
        }
        .navigationTitle(section.title)
        #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .background(Color.dashboardBackground.ignoresSafeArea())
    }
}

// MARK: - Card navigation

private extension View {
    /// Makes the whole card a link to `section`, with a chevron that only signals it. For panels
    /// whose content has no controls of its own; the others keep `expandable(to:)`.
    func wholeCardLink(to section: AppSection) -> some View {
        environment(\.panelCardLink, AnyView(
            NavigationLink(value: section) {
                Color.clear
            }
            .accessibilityLabel("Show all \(section.title)")
        ))
        .environment(\.panelAccessory, AnyView(
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.secondaryLabel)
                .accessibilityHidden(true)
        ))
        .panelHoverEffect()
    }

    /// Adds a "show all" chevron to this panel's header that pushes `section` onto the enclosing
    /// NavigationStack.
    func expandable(to section: AppSection) -> some View {
        environment(\.panelAccessory, AnyView(
            NavigationLink(value: section) {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.secondaryLabel)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Show all \(section.title)")
        ))
    }
}
