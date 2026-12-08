import SwiftUI

// MARK: - DashboardView (T041 + T093 toolbar button)

// US1: single-column iPhone layout hosting ClockPanelView, LocationPanelView, EventsPanelView.
// Additional panels (Weather T052, Tasks T060, Photos T068, Jam T076) are integrated in their
// respective tasks. DashboardView changes MUST be serialised to avoid merge conflicts
// (see tasks.md Notes — T041, T052, T060, T068, T076, T077, T093).

struct DashboardView: View {
    @State private var viewModel: DashboardViewModel
    @State private var weatherVM: WeatherViewModel
    @State private var tasksVM: TasksViewModel
    @State private var photoVM: PhotoViewModel
    @State private var jamVM: JamViewModel

    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Environment(\.verticalSizeClass) private var vSizeClass

    init(
        viewModel: DashboardViewModel = DashboardViewModel.makeDefault(),
        weatherVM: WeatherViewModel = WeatherViewModel.makeDefault(),
        tasksVM: TasksViewModel = TasksViewModel.makeDefault(),
        photoVM: PhotoViewModel = PhotoViewModel.makeDefault(),
        jamVM: JamViewModel = JamViewModel.makeDefault()
    ) {
        _viewModel = State(initialValue: viewModel)
        _weatherVM = State(initialValue: weatherVM)
        _tasksVM = State(initialValue: tasksVM)
        _photoVM = State(initialValue: photoVM)
        _jamVM = State(initialValue: jamVM)
    }

    /// macOS has no size classes (the environment values are nil there), but a Mac window is always
    /// a regular-width, regular-height canvas.
    private var isRegularWidth: Bool {
        #if os(macOS)
            true
        #else
            hSizeClass == .regular
        #endif
    }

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

    var body: some View {
        if isRegularWidth {
            // iPad Regular Width: Content is hosted in NavigationSplitView detail column
            dashboardContent
                .navigationTitle("Sonas")
                .onReceive(NotificationCenter.default.publisher(for: .sonasRefreshRequested)) { _ in
                    Task { await viewModel.refreshAll() }
                }
        } else {
            // iPhone / iPad Compact Width: Use standard NavigationStack and TabBar
            NavigationStack {
                dashboardContent
                    .navigationTitle("Sonas")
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
                        SettingsView(tasksVM: tasksVM, eventsVM: viewModel.eventsVM, jamVM: jamVM, photoVM: photoVM)
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sonasRefreshRequested)) { _ in
                        Task { await viewModel.refreshAll() }
                    }
            }
            .background(Color.dashboardBackground.ignoresSafeArea())
        }
    }

    // MARK: - Adaptive layout (T077)

    @ViewBuilder
    private var dashboardContent: some View {
        if isRegularWidth, isRegularHeight {
            // iPad / Mac — adaptive multi-column grid (research.md §Decision 8)
            wideLayout
        } else if isRegularWidth {
            // Large iPhone landscape — 2-column
            twoColumnLayout
        } else {
            // iPhone portrait — single column
            singleColumnLayout
        }
    }

    // MARK: - Adaptive grid (iPad / Mac)

    private var wideLayout: some View {
        ScrollView {
            LazyVGrid(columns: Self.adaptiveColumns, spacing: 24) {
                ClockPanelView()
                LocationPanelView(viewModel: viewModel.locationVM).accessibilityIdentifier("LocationPanel")
                EventsPanelView(viewModel: viewModel.eventsVM).accessibilityIdentifier("EventsPanel")
                WeatherPanelView(viewModel: weatherVM).accessibilityIdentifier("WeatherPanel")
                PhotoGalleryView(viewModel: photoVM).accessibilityIdentifier("PhotosPanel")
                TasksPanelView(viewModel: tasksVM).accessibilityIdentifier("TasksPanel")
                JamPanelView(viewModel: jamVM).accessibilityIdentifier("JamPanel")
            }
            .padding(16)
        }
    }

    // MARK: - Two-column (iPhone landscape)

    private var twoColumnLayout: some View {
        ScrollView {
            LazyVGrid(
                columns: [.init(.flexible()), .init(.flexible())],
                spacing: 24,
            ) {
                ClockPanelView()
                LocationPanelView(viewModel: viewModel.locationVM)
                EventsPanelView(viewModel: viewModel.eventsVM)
                WeatherPanelView(viewModel: weatherVM)
                PhotoGalleryView(viewModel: photoVM)
                TasksPanelView(viewModel: tasksVM)
                JamPanelView(viewModel: jamVM).gridCellColumns(2)
            }
            .padding(16)
        }
    }

    // MARK: - Single-column (iPhone portrait — US1)

    private var singleColumnLayout: some View {
        RefreshableScrollView {
            await viewModel.refreshAll()
        } content: {
            VStack(spacing: 16) {
                ClockPanelView()

                LocationPanelView(viewModel: viewModel.locationVM)
                    .accessibilityIdentifier("LocationPanel")

                EventsPanelView(viewModel: viewModel.eventsVM)
                    .accessibilityIdentifier("EventsPanel")

                WeatherPanelView(viewModel: weatherVM)
                    .accessibilityIdentifier("WeatherPanel")

                TasksPanelView(viewModel: tasksVM)
                    .accessibilityIdentifier("TasksPanel")

                PhotoGalleryView(viewModel: photoVM)
                    .accessibilityIdentifier("PhotosPanel")

                JamPanelView(viewModel: jamVM)
                    .accessibilityIdentifier("JamPanel")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }
}
