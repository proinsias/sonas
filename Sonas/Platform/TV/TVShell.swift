import Foundation
import SwiftUI
#if os(tvOS)
    import TVServices
#endif

// MARK: - TVShell (T016, T019)

@Observable
@MainActor
final class TVShell {
    private(set) var calendarEvents: [CalendarEvent] = []
    private(set) var isCalendarLoading = true
    private(set) var calendarNeedsAuth = false
    private(set) var calendarLastUpdated: Date?
    private(set) var calendarFetchFailed = false

    /// The App Group the Top Shelf extension reads its snapshot and photo from.
    private static let topShelfAppGroup = "group.com.sonas.topshelf"
    /// The photo last saved for the Top Shelf, so an unchanged photo isn't exported and written again.
    @ObservationIgnored private var topShelfPhotoID: String?

    private let calendarService: TVCalendarServiceProtocol
    let nowPlayingVM: NowPlayingViewModel
    let weatherVM: WeatherViewModel
    let locationVM: LocationViewModel
    let photoVM: PhotoViewModel
    let tasksVM: TasksViewModel

    init(
        calendarService: TVCalendarServiceProtocol,
        nowPlayingVM: NowPlayingViewModel,
        weatherVM: WeatherViewModel,
        locationVM: LocationViewModel,
        photoVM: PhotoViewModel,
        tasksVM: TasksViewModel
    ) {
        self.calendarService = calendarService
        self.nowPlayingVM = nowPlayingVM
        self.weatherVM = weatherVM
        self.locationVM = locationVM
        self.photoVM = photoVM
        self.tasksVM = tasksVM
    }

    static func makeDefault() -> TVShell {
        let useMockCalendar = ProcessInfo.processInfo.environment["USE_MOCK_CALENDAR"] == "1"
        let useMockLocation = ProcessInfo.processInfo.environment["USE_MOCK_LOCATION"] == "1"
        // No stand-in home place is saved for mock runs: mock weather uses WeatherViewModel's `fallbackHome`,
        // and a made-up place saved here would be published to the family's devices by the next non-mock run.

        let calService: TVCalendarServiceProtocol = useMockCalendar
            ? TVCalendarServiceMock()
            : TVCalendarService()

        let locationVM = LocationViewModel(
            service: useMockLocation ? LocationServiceMock() : LocationService()
        )

        return TVShell(
            calendarService: calService,
            nowPlayingVM: NowPlayingViewModel.makeDefault(),
            weatherVM: WeatherViewModel.makeDefault(),
            locationVM: locationVM,
            photoVM: PhotoViewModel.makeDefault(),
            tasksVM: TasksViewModel.makeDefault()
        )
    }

    /// Initial load of everything. Call once; use `runRefreshLoop()` afterwards.
    func loadAll() async {
        // A place chosen on the iPhone arrives through the shared keychain.
        AppConfiguration.shared.adoptSyncedHomePlace()
        // Locations start on their own: `start()` returns only once CloudKit answers, and a first fetch that
        // fails (no network at boot) used to hold up the calendar, Now Playing, the Top Shelf and the
        // refresh loop for good.
        Task { await self.locationVM.start() }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.weatherVM.start() }
            group.addTask { await self.photoVM.load() }
            group.addTask { await self.tasksVM.start() }
        }
        await refreshCalendar()
        await refreshNowPlaying()
        writeTopShelfSnapshot()
    }

    /// Keeps a wall-mounted display fresh: Now Playing and family locations every minute, the calendar once it is
    /// `calendarRefreshInterval` old. (Weather refreshes itself via its view model.)
    func runRefreshLoop() async {
        var tick = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))
            tick += 1
            if AppConfiguration.shared.adoptSyncedHomePlace() {
                await weatherVM.refresh()
            }
            await refreshNowPlaying()
            // The Apple TV gets no CloudKit push, so it asks for the family's locations.
            await locationVM.refresh()
            var calendarLoaded = false
            if Self.isCalendarDue(lastUpdated: calendarLastUpdated, now: .now) {
                await refreshCalendar()
                calendarLoaded = !calendarFetchFailed && !calendarNeedsAuth
            }
            // A failing calendar is retried every tick; the Top Shelf needn't be rewritten that often.
            if calendarLoaded || tick.isMultiple(of: 5) {
                writeTopShelfSnapshot()
            }
        }
    }

    /// How old a loaded calendar may get before the refresh loop fetches it again.
    static let calendarRefreshInterval: TimeInterval = 5 * 60

    /// True when the refresh loop should fetch the calendar now: it has never loaded, or it last loaded at least
    /// `calendarRefreshInterval` before `now`.
    ///
    /// Goes by age rather than by counting ticks, so the first tick after the Apple TV wakes from sleep replaces
    /// a list that went stale while it slept, and a failed load (the first one included, while `lastUpdated` is
    /// still nil) is retried on the next tick rather than five minutes later.
    static func isCalendarDue(lastUpdated: Date?, now: Date) -> Bool {
        guard let lastUpdated else { return true }
        return now.timeIntervalSince(lastUpdated) >= calendarRefreshInterval
    }

    func refreshCalendar() async {
        // Only the very first load shows the spinner (isCalendarLoading starts true). A failing calendar is now
        // retried every minute, so a retry that brought the spinner back would hide "Calendar unavailable" or
        // "Connect Google Calendar" for as long as each request takes.
        do {
            calendarEvents = try await calendarService.fetchUpcomingEvents(hours: 48)
            calendarLastUpdated = .now
            calendarFetchFailed = false
            calendarNeedsAuth = false
        } catch {
            calendarNeedsAuth = calendarService.needsReauth
            if calendarService.needsReauth {
                // Disconnected on the iPhone or revoked: stop showing that account's events, here and on the
                // Top Shelf, which is written from this list.
                calendarEvents = []
                calendarFetchFailed = false
            } else {
                calendarFetchFailed = true
            }
        }
        isCalendarLoading = false
    }

    /// Apple TV can't sign in to Spotify; it reads the account connected on the iPhone, iPad or Mac
    /// (the refresh token syncs through iCloud Keychain).
    func refreshNowPlaying() async {
        await nowPlayingVM.refresh()
    }

    /// Publishes the first photo and the next event for the Top Shelf extension, then tells tvOS to reload it.
    func writeTopShelfSnapshot() {
        #if os(tvOS)
            let photo = photoVM.photos.first
            let nextEvent = calendarEvents.first { $0.startDate > .now }

            Task {
                // A photo that can't be saved leaves it out of the snapshot; the next event is still written.
                let photoURL = await self.saveTopShelfPhoto(photo)
                let snapshot = TVTopShelfSnapshot(
                    photoFileURL: photoURL,
                    nextEventTitle: nextEvent?.title,
                    nextEventStart: nextEvent?.startDate,
                    updatedAt: .now
                )
                do {
                    let snapshotData = try JSONEncoder().encode(snapshot)
                    let userDefaults = UserDefaults(suiteName: Self.topShelfAppGroup)
                    userDefaults?.set(snapshotData, forKey: "TopShelfSnapshot")
                    // Without this tvOS reloads the Top Shelf only on its own schedule, which can leave an event
                    // that has already ended on the Home screen.
                    TVTopShelfContentProvider.topShelfContentDidChange()
                } catch {
                    SonasLogger.error(SonasLogger.app, "Failed to write Top Shelf snapshot", error: error)
                }
            }
        #endif
    }

    #if os(tvOS)
        /// Saves `photo` where the Top Shelf extension can read it.
        /// - Returns: The file's URL, or nil when there is no photo or it couldn't be saved (logged).
        private func saveTopShelfPhoto(_ photo: Photo?) async -> URL? {
            guard let photo, let containerURL = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: Self.topShelfAppGroup
            ) else { return nil }
            let targetURL = containerURL.appendingPathComponent("topshelf_photo.jpg")
            // The snapshot is written every few minutes and the photo rarely changes: skip exporting and
            // rewriting several megabytes of the same photo each time.
            let isSaved = FileManager.default.fileExists(atPath: targetURL.path(percentEncoded: false))
            if photo.id == topShelfPhotoID, isSaved { return targetURL }
            do {
                let data = try await photoVM.loadFullImage(for: photo)
                // Atomic: the extension may read the file while it is being replaced.
                try data.write(to: targetURL, options: .atomic)
                topShelfPhotoID = photo.id
                return targetURL
            } catch {
                SonasLogger.error(SonasLogger.photos, "Failed to save the Top Shelf photo", error: error)
                return nil
            }
        }
    #endif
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
/// The Apple TV screensaver is disabled so the dashboard stays up; `burnInProtected` shifts the
/// layout a few points each minute and, after `BurnInSchedule.idleInterval` without input, runs a
/// full-screen ambient animation (see `AmbientView`).
struct TVShellView: View {
    @State private var shell = TVShell.makeDefault()
    @State private var selectedPanel: AppSection?
    @State private var config = AppConfiguration.shared
    @FocusState private var focusedPanel: AppSection?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            HStack(alignment: .top, spacing: Layout.gridSpacing) {
                leftColumn
                rightColumn.frame(width: 700)
            }
            .padding(Layout.screenInsets)
            .background(Color.dashboardBackground.ignoresSafeArea())
            .navigationDestination(item: $selectedPanel) { section in
                TVPanelDetailView(section: section, shell: shell)
            }
        }
        // Screensaver off + pixel shift + ambient animation after 10 idle minutes.
        .burnInProtected(
            photoVM: shell.photoVM,
            activity: [focusedPanel?.rawValue, selectedPanel?.rawValue, config.appearanceMode.rawValue,
                       String(config.useFahrenheit)] as [String?]
        )
        .flushesTasksInBackground(shell.tasksVM)
        // A Todoist account connected on the iPhone shows when the TV wakes, not at the next 5-minute tick.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await shell.tasksVM.refresh() }
            }
        }
        .task {
            focusedPanel = focusedPanel ?? .weather
            await shell.loadAll()
            await shell.runRefreshLoop()
        }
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
                tile(.nowPlaying, id: "NowPlayingPanel") {
                    TVNowPlayingPanel(
                        track: shell.nowPlayingVM.track,
                        isConnected: shell.nowPlayingVM.isConnected,
                        error: shell.nowPlayingVM.error,
                        staleSince: shell.nowPlayingVM.error != nil ? shell.nowPlayingVM.lastUpdated : nil
                    )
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
            } label: {
                Label("Theme: \(config.appearanceMode.shortTitle)", systemImage: "circle.lefthalf.filled")
            }
            .accessibilityInfo("Theme", hint: "Cycle between system, light, dark and automatic")
            .accessibilityValue(config.appearanceMode.title)
            .accessibilityIdentifier("AppearanceButton")

            Button {
                config.useFahrenheit.toggle()
            } label: {
                Label(config.useFahrenheit ? "°F" : "°C", systemImage: "thermometer.medium")
            }
            .accessibilityInfo("Temperature unit", hint: "Switch between Celsius and Fahrenheit")
            .accessibilityValue(config.useFahrenheit ? "Fahrenheit" : "Celsius")
            .accessibilityIdentifier("UnitButton")
        }
        .tvChipButtons()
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
