import SwiftUI

// MARK: - DashboardView (T041 + T093 toolbar button)

// US1: single-column iPhone layout hosting HomeHeroView, LocationPanelView, EventsPanelView.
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

    private static let gridSpacing: CGFloat = 24

    /// Width of the wide layout's content, measured so the column plan can follow it.
    @State private var contentWidth: CGFloat = 800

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
                .background(Color.detailCanvas.ignoresSafeArea())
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
            // iPad / Mac: hero, then a planned one-to-three column grid (research.md §Decision 8)
            wideLayout
        } else if !isRegularHeight {
            // iPhone landscape — adaptive grid (2 columns on most phones)
            twoColumnLayout
        } else {
            // iPhone portrait — single column
            singleColumnLayout
        }
    }

    // MARK: - Planned grid (iPad / Mac)

    /// The hero across the top, then the cards in the columns `DashboardGridPlan` picks for the
    /// current width.
    private var wideLayout: some View {
        // The scroll view's content can hug its own width, so the column's width is read here.
        GeometryReader { proxy in
            RefreshableScrollView {
                await refreshAll()
            } content: {
                VStack(spacing: Self.gridSpacing) {
                    HomeHeroView(weatherVM: weatherVM)
                    HStack(alignment: .top, spacing: Self.gridSpacing) {
                        ForEach(gridColumns.indices, id: \.self) { index in
                            VStack(spacing: Self.gridSpacing) {
                                ForEach(gridColumns[index], id: \.self) { panel in
                                    widePanel(panel)
                                        .environment(\.panelResizeKey, "dashboard.\(panel)")
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                        }
                    }
                }
                .padding(16)
            }
            .onChange(of: proxy.size.width, initial: true) { _, width in
                contentWidth = width
            }
        }
    }

    private var gridColumns: [[DashboardPanel]] {
        DashboardGridPlan.columns(forWidth: contentWidth)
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
            .environment(\.panelResizeKey, "detail.\(section.title)")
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

// MARK: - Wide layout cards

private extension DashboardView {
    /// The card for one slot of the planned grid, with the identifier the UI tests look for.
    @ViewBuilder
    private func widePanel(_ panel: DashboardPanel) -> some View {
        switch panel {
        case .events: EventsPanelView(viewModel: viewModel.eventsVM).accessibilityIdentifier("EventsPanel")
        case .family: LocationPanelView(viewModel: viewModel.locationVM).accessibilityIdentifier("LocationPanel")
        case .weather: WeatherPanelView(viewModel: weatherVM).accessibilityIdentifier("WeatherPanel")
        case .photos: PhotoGalleryView(viewModel: photoVM).accessibilityIdentifier("PhotosPanel")
        case .tasks: TasksPanelView(viewModel: tasksVM).accessibilityIdentifier("TasksPanel")
        case .nowPlaying: NowPlayingPanelView(viewModel: nowPlayingVM).accessibilityIdentifier("NowPlayingPanel")
        }
    }
}
