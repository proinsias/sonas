import CoreLocation
import Foundation
import SwiftUI

// MARK: - TVShell (T016, T019)

@Observable
@MainActor
final class TVShell {
    private(set) var calendarEvents: [CalendarEvent] = []
    private(set) var currentTrack: TVCurrentTrack?
    private(set) var isCalendarLoading = true
    private(set) var calendarNeedsAuth = false
    private(set) var calendarLastUpdated: Date?
    private(set) var calendarFetchFailed = false

    private let calendarService: TVCalendarServiceProtocol
    let spotifyService: any TVSpotifyReadServiceProtocol
    let weatherVM: WeatherViewModel
    let locationVM: LocationViewModel
    let photoVM: PhotoViewModel
    let tasksVM: TasksViewModel

    init(
        calendarService: TVCalendarServiceProtocol,
        spotifyService: any TVSpotifyReadServiceProtocol,
        weatherVM: WeatherViewModel,
        locationVM: LocationViewModel,
        photoVM: PhotoViewModel,
        tasksVM: TasksViewModel
    ) {
        self.calendarService = calendarService
        self.spotifyService = spotifyService
        self.weatherVM = weatherVM
        self.locationVM = locationVM
        self.photoVM = photoVM
        self.tasksVM = tasksVM
    }

    static func makeDefault() -> TVShell {
        let useMockWeather = ProcessInfo.processInfo.environment["USE_MOCK_WEATHER"] == "1"
        let useMockCalendar = ProcessInfo.processInfo.environment["USE_MOCK_CALENDAR"] == "1"
        let useMockJam = ProcessInfo.processInfo.environment["USE_MOCK_JAM"] == "1"
        let useMockLocation = ProcessInfo.processInfo.environment["USE_MOCK_LOCATION"] == "1"

        if useMockWeather || useMockLocation, AppConfiguration.shared.homeLocation == nil {
            AppConfiguration.shared.homeLocation = CLLocationCoordinate2D(latitude: 37.3346, longitude: -122.0090)
            AppConfiguration.shared.homeLocationName = "Cupertino, CA"
        }

        let calService: TVCalendarServiceProtocol = useMockCalendar
            ? TVCalendarServiceMock()
            : TVCalendarService()

        let spotifyService: any TVSpotifyReadServiceProtocol = useMockJam
            ? TVSpotifyReadServiceMock()
            : TVSpotifyReadService()

        let locationVM = LocationViewModel(
            service: useMockLocation ? LocationServiceMock() : LocationService()
        )

        return TVShell(
            calendarService: calService,
            spotifyService: spotifyService,
            weatherVM: WeatherViewModel.makeDefault(),
            locationVM: locationVM,
            photoVM: PhotoViewModel.makeDefault(),
            tasksVM: TasksViewModel.makeDefault()
        )
    }

    /// Initial load of everything. Call once; use `runRefreshLoop()` afterwards.
    func loadAll() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.weatherVM.start() }
            group.addTask { await self.locationVM.start() }
            group.addTask { await self.photoVM.load() }
            group.addTask { await self.tasksVM.start() }
        }
        await refreshCalendar()
        await refreshNowPlaying()
        writeTopShelfSnapshot()
    }

    /// Keeps a wall-mounted display fresh: Now Playing every minute, calendar every 5 minutes.
    /// (Weather and location refresh themselves via their view models.)
    func runRefreshLoop() async {
        var tick = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            tick += 1
            await refreshNowPlaying()
            if tick.isMultiple(of: 5) {
                await refreshCalendar()
                writeTopShelfSnapshot()
            }
        }
    }

    func refreshCalendar() async {
        // Only show the spinner on the very first load; later refreshes keep the current list visible.
        if calendarEvents.isEmpty { isCalendarLoading = true }
        do {
            calendarEvents = try await calendarService.fetchUpcomingEvents(hours: 48)
            calendarLastUpdated = .now
            calendarFetchFailed = false
            calendarNeedsAuth = false
        } catch {
            calendarNeedsAuth = calendarService.needsReauth
            if !calendarService.needsReauth {
                calendarFetchFailed = true
            }
        }
        isCalendarLoading = false
    }

    func refreshNowPlaying() async {
        currentTrack = try? await spotifyService.fetchCurrentlyPlaying()
    }

    func writeTopShelfSnapshot() {
        #if os(tvOS)
            let photo = photoVM.photos.first
            let nextEvent = calendarEvents.first { $0.startDate > .now }

            Task {
                do {
                    var photoURL: URL?
                    if let photo {
                        let data = try await self.photoVM.loadFullImage(for: photo)
                        if let containerURL = FileManager.default.containerURL(
                            forSecurityApplicationGroupIdentifier: "group.com.sonas.topshelf"
                        ) {
                            let targetURL = containerURL.appendingPathComponent("topshelf_photo.jpg")
                            try data.write(to: targetURL)
                            photoURL = targetURL
                        }
                    }

                    let snapshot = TVTopShelfSnapshot(
                        photoFileURL: photoURL,
                        nextEventTitle: nextEvent?.title,
                        nextEventStart: nextEvent?.startDate,
                        updatedAt: .now
                    )

                    let encoder = JSONEncoder()
                    let snapshotData = try encoder.encode(snapshot)
                    let userDefaults = UserDefaults(suiteName: "group.com.sonas.topshelf")
                    userDefaults?.set(snapshotData, forKey: "TopShelfSnapshot")
                } catch {
                    print("Failed to write Top Shelf snapshot: \(error.localizedDescription)")
                }
            }
        #endif
    }
}

// MARK: - TVShellView

/// The tvOS home screen.
///
/// Designed to be useful with no input (big clock, weather, rotating photos, what's next) and
/// fully navigable with the remote: every tile is focusable and opens a detail screen.
///
///     ┌───────────────────────────────┬───────────────┐
///     │ clock + weather (hero)        │ Coming Up     │
///     ├───────────────────────────────┤ Tasks         │
///     │ photo slideshow               │ Family        │
///     ├──────────────────┬────────────┤               │
///     │ Now Playing      │ [theme][°] │               │
///     └──────────────────┴────────────┴───────────────┘
///
/// The Apple TV screensaver is disabled so the dashboard stays up; to protect the panel from
/// burn-in the dashboard shifts a few points each minute and, after `TVBurnInSchedule.idleInterval`
/// without input, a full-screen ambient animation runs (see `TVAmbientView`).
struct TVShellView: View {
    @State private var shell = TVShell.makeDefault()
    @State private var selectedPanel: AppSection?
    @State private var config = AppConfiguration.shared
    @FocusState private var focusedPanel: AppSection?

    // Burn-in protection
    private let schedule = TVBurnInSchedule.standard
    @State private var lastActivity = Date.now
    @State private var ambientStartedAt: Date?
    @State private var pixelShift = CGSize.zero

    private var isAmbient: Bool {
        ambientStartedAt != nil
    }

    var body: some View {
        ZStack {
            NavigationStack {
                HStack(alignment: .top, spacing: Layout.gridSpacing) {
                    leftColumn
                    rightColumn.frame(width: 700)
                }
                .padding(Layout.screenInsets)
                .offset(pixelShift)
                .animation(.easeInOut(duration: 2), value: pixelShift)
                .background(Color.dashboardBackground.ignoresSafeArea())
                .navigationDestination(item: $selectedPanel) { section in
                    TVPanelDetailView(section: section, shell: shell)
                }
            }
            // Unfocusable while the ambient layer is up so the remote can't move focus beneath it.
            .disabled(isAmbient)

            if isAmbient {
                TVAmbientView(photoVM: shell.photoVM) { endAmbient() }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.8), value: isAmbient)
        .onChange(of: focusedPanel) { _, _ in noteActivity() }
        .onChange(of: selectedPanel) { _, _ in noteActivity() }
        #if os(tvOS)
            .onMoveCommand { _ in noteActivity() }
        #endif
            .task {
                focusedPanel = focusedPanel ?? .weather
                await shell.loadAll()
                await shell.runRefreshLoop()
            }
            .task { await runBurnInLoop() }
            .onAppear { setScreensaverDisabled(true) }
            .onDisappear { setScreensaverDisabled(false) }
    }

    // MARK: Burn-in protection

    private func noteActivity() {
        lastActivity = .now
    }

    private func endAmbient() {
        ambientStartedAt = nil
        lastActivity = .now
    }

    /// Checks every few seconds whether to start or end the ambient animation, and rotates the
    /// dashboard's pixel shift once a minute.
    private func runBurnInLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            let now = Date.now
            if let started = ambientStartedAt {
                if schedule.shouldEnd(now: now, startedAt: started) { endAmbient() }
            } else if schedule.shouldStart(now: now, lastActivity: lastActivity) {
                ambientStartedAt = now
            }
            let minute = Int(now.timeIntervalSinceReferenceDate / 60)
            pixelShift = schedule.pixelShift(minuteIndex: minute)
        }
    }

    /// Keeps the dashboard on screen instead of letting the Apple TV start its screensaver.
    /// (The Apple TV can still go to sleep per Settings > General > Sleep After.)
    private func setScreensaverDisabled(_ disabled: Bool) {
        #if os(tvOS)
            UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }

    // MARK: Columns

    private var leftColumn: some View {
        VStack(spacing: Layout.gridSpacing) {
            tile(.weather, id: "WeatherPanel") {
                TVHeroPanel(vm: shell.weatherVM, useFahrenheit: config.useFahrenheit)
            }
            .fixedSize(horizontal: false, vertical: true)

            tile(.photos, id: "PhotosPanel") {
                TVSlideshowPanelView(vm: shell.photoVM)
            }

            HStack(spacing: Layout.gridSpacing) {
                tile(.jam, id: "JamPanel") {
                    TVNowPlayingPanel(track: shell.currentTrack)
                }
                preferenceChips
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var rightColumn: some View {
        VStack(spacing: Layout.gridSpacing) {
            tile(.calendar, id: "EventsPanel") {
                TVEventsPanel(
                    events: shell.calendarEvents,
                    isLoading: shell.isCalendarLoading,
                    needsAuth: shell.calendarNeedsAuth,
                    isFetchFailed: shell.calendarFetchFailed,
                    lastUpdated: shell.calendarLastUpdated
                )
            }

            tile(.tasks, id: "TasksPanel") {
                TVTasksPanel(vm: shell.tasksVM)
            }

            tile(.location, id: "LocationPanel") {
                TVLocationPanel(vm: shell.locationVM)
            }
        }
    }

    /// Theme and temperature-unit toggles. Apple TV has no Settings screen of its own for these.
    private var preferenceChips: some View {
        VStack(alignment: .leading, spacing: Layout.spacingS) {
            Button {
                config.appearanceMode = config.appearanceMode.next
                noteActivity()
            } label: {
                Label("Theme: \(config.appearanceMode.shortTitle)", systemImage: "circle.lefthalf.filled")
            }
            .accessibilityInfo("Theme", hint: "Cycle between system, light, dark and automatic")
            .accessibilityValue(config.appearanceMode.title)
            .accessibilityIdentifier("AppearanceButton")

            Button {
                config.useFahrenheit.toggle()
                noteActivity()
            } label: {
                Label(config.useFahrenheit ? "°F" : "°C", systemImage: "thermometer.medium")
            }
            .accessibilityInfo("Temperature unit", hint: "Switch between Celsius and Fahrenheit")
            .accessibilityValue(config.useFahrenheit ? "Fahrenheit" : "Celsius")
            .accessibilityIdentifier("UnitButton")
        }
        .buttonStyle(TVChipButtonStyle())
    }

    // MARK: Tile helper

    private func tile(
        _ section: AppSection,
        id: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        Button { selectedPanel = section } label: { content() }
            .buttonStyle(TVCardButtonStyle())
            .accessibilityIdentifier(id)
            .focused($focusedPanel, equals: section)
    }
}
