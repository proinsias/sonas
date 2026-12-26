import Foundation
import Observation

// MARK: - EventsViewModel (T038)

@Observable
@MainActor
final class EventsViewModel {
    // MARK: Published state

    private(set) var events: [CalendarEvent] = []
    private(set) var isLoading: Bool = true
    private(set) var error: PanelError?
    private(set) var isGoogleConnected: Bool
    private(set) var needsGoogleReconnect: Bool = false
    /// Why the last Connect Google Calendar failed, for Settings, which doesn't show `error` (only the
    /// dashboard card does). Nil after a success or a closed sign-in page.
    private(set) var googleConnectError: String?
    /// When the events on screen were last fetched successfully.
    private(set) var lastUpdated: Date?
    /// True while the events shown are from an earlier fetch because the latest one failed
    /// (drives the panel's offline badge). Mirrors `TasksViewModel.liveDataFailed`.
    private(set) var liveDataFailed: Bool = false

    // MARK: Dependencies

    private var hasLoaded = false
    private var loadTask: Task<Void, Never>?
    private var pendingStoreRefresh: Task<Void, Never>?
    private let service: any CalendarServiceProtocol
    private let cache: CacheServiceProtocol

    init(service: any CalendarServiceProtocol, cache: CacheServiceProtocol? = nil) {
        self.service = service
        self.cache = cache ?? CacheService.shared
        isGoogleConnected = service.isGoogleConnected
    }

    // MARK: - Data loading

    /// Loads the events once at a time. The dashboard card and the Calendar screen both load when they appear,
    /// and a load that ran inside the caller's own task failed whenever that view went away mid-request (the
    /// window changing size or opening full screen does this). Running it as its own task lets later callers
    /// wait for the same load, and a cancelled caller leaves it running.
    func load() async {
        if let loadTask {
            await loadTask.value
            return
        }
        // The load clears itself when it ends, so a caller that waited for it can start a fresh one at once (see
        // `reloadAfterInFlightLoad`), and a caller that resumes late can't clear a newer load.
        let task = Task {
            await self.performLoad()
            self.loadTask = nil
        }
        loadTask = task
        await task.value
    }

    /// Loads again after any load already running. That load may have read the calendars before the change the
    /// caller knows of (an edit in Calendar, Google connected or disconnected), and joining it would show the
    /// old events until the next five-minute refresh.
    private func reloadAfterInFlightLoad() async {
        if let loadTask {
            await loadTask.value
            // A calendar change that came in meanwhile cancelled this request and will load for itself.
            guard !Task.isCancelled else { return }
        }
        await load()
    }

    private func performLoad() async {
        // Only the first load shows the skeleton; a refresh keeps the events on screen.
        if !hasLoaded { isLoading = true }
        error = nil
        do {
            let fetched = try await service.fetchUpcomingEvents(hours: 48)
            isGoogleConnected = service.isGoogleConnected
            needsGoogleReconnect = service.needsGoogleReconnect
            if service.googleFetchFailed, !needsGoogleReconnect {
                keepEarlierGoogleEvents(with: fetched)
            } else {
                events = fetched
                lastUpdated = Date()
                liveDataFailed = false
            }
            // The Mac menu bar popover reads its next event from the cache.
            try? await cache.saveEvents(events)

            #if os(macOS)
                let upcoming = events
                Task { await MacNotificationService.shared.syncCalendarReminders(for: upcoming) }
            #endif
        } catch CalendarServiceError.eventKitPermissionDenied {
            error = .permissionDenied
            liveDataFailed = false
        } catch {
            // The service marks Google as needing a reconnect when it answers 401; without copying the
            // flags here the panel never offered the reconnect button after a failed load.
            isGoogleConnected = service.isGoogleConnected
            needsGoogleReconnect = service.needsGoogleReconnect
            if events.isEmpty {
                self.error = PanelError(
                    title: "Calendar Unavailable",
                    message: error.localizedDescription,
                    isRetryable: true,
                )
            }
            // With events already on screen, keep them and let the panel say the refresh failed.
            liveDataFailed = !events.isEmpty
        }
        hasLoaded = true
        isLoading = false
    }

    /// Google failed but the device's own calendars loaded. The Google events from the last good load that are
    /// not over yet stay beside the fresh ones, marked as not up to date, instead of vanishing until Google
    /// answers again. (A Google grant that needs reconnecting is not this case: its prompt says why they went.)
    private func keepEarlierGoogleEvents(with fetched: [CalendarEvent]) {
        let earlierGoogle = events.filter { $0.source == .google }
        events = CalendarMerge.merged(fetched + earlierGoogle, now: Date())
        liveDataFailed = true
    }

    func refresh() async {
        await load()
    }

    /// Loads now and then every `interval` until the calling task is cancelled (attach it with `.task`, so
    /// leaving the screen stops it and coming back never starts a second loop). Matches the Apple TV's
    /// five-minute calendar refresh.
    func run(every interval: Duration = .seconds(5 * 60)) async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: interval)
        }
    }

    /// Refreshes shortly after the device's calendar database changes, so an event added, moved or deleted in
    /// Calendar shows here at once instead of at the next five-minute refresh. EventKit posts several changes in
    /// a row while it syncs; changes that arrive within `delay` of each other cause one refresh.
    func calendarStoreDidChange(after delay: Duration = .seconds(1)) {
        pendingStoreRefresh?.cancel()
        pendingStoreRefresh = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.reloadAfterInFlightLoad()
        }
    }

    func disconnectGoogle() async {
        await service.disconnectGoogleAccount()
        isGoogleConnected = false
        needsGoogleReconnect = false
        // Only Google's events go: the device's own calendars are still connected. Loading again also rewrites
        // the cache the Mac menu bar reads and the Mac's event reminders, which kept Google's until the next
        // refresh.
        events = events.filter { $0.source != .google }
        await reloadAfterInFlightLoad()
    }

    func reconnectGoogle() async {
        googleConnectError = nil
        do {
            try await service.connectGoogleAccount()
            isGoogleConnected = true
            needsGoogleReconnect = false
            await reloadAfterInFlightLoad()
        } catch let error where GoogleGrant.isCancellation(error) {
            // The user closed Google's sign-in page. Nothing failed, so the panel keeps its events.
        } catch {
            googleConnectError = error.localizedDescription
            self.error = PanelError(
                title: "Google Connection Failed",
                message: error.localizedDescription,
                isRetryable: true,
            )
        }
    }
}
