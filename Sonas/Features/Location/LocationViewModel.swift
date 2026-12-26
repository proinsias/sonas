import Foundation
import Observation

// MARK: - LocationViewModel (T036)

@Observable
@MainActor
final class LocationViewModel {
    // MARK: Published state

    private(set) var members: [FamilyMember] = []
    private(set) var isLoading: Bool = true
    private(set) var error: PanelError?

    // MARK: Dependencies

    /// Called when a member's place changes, never for the first update after launch.
    typealias ArrivalHandler = @Sendable (_ memberName: String, _ placeName: String) async -> Void

    private let service: any LocationServiceProtocol
    private let cache: CacheServiceProtocol
    private let onArrival: ArrivalHandler?
    private var streamTask: Task<Void, Never>?
    private var arrivalDetector = ArrivalDetector()
    private var hasReceivedMembers = false
    /// Panels currently inside `run()`.
    private var activeRuns = 0
    private var runStart: Task<Void, Never>?

    /// Mac posts a user notification; other platforms have none.
    static var defaultArrivalHandler: ArrivalHandler? {
        #if os(macOS)
            return { name, place in
                await MacNotificationService.shared.scheduleLocationArrival(memberName: name, placeName: place)
            }
        #else
            return nil
        #endif
    }

    init(
        service: any LocationServiceProtocol,
        onArrival: ArrivalHandler? = LocationViewModel.defaultArrivalHandler,
        cache: CacheServiceProtocol? = nil
    ) {
        self.service = service
        self.cache = cache ?? CacheService.shared
        self.onArrival = onArrival
    }

    /// `members` capped at `limit` when given; `hidden` counts the ones the cap left out.
    static func capped(_ members: [FamilyMember], to limit: Int?) -> (shown: [FamilyMember], hidden: Int) {
        guard let limit, members.count > limit else { return (members, 0) }
        return (Array(members.prefix(limit)), members.count - limit)
    }

    // MARK: - Lifecycle

    func start() async {
        guard !showUnavailableIfNeeded() else { return }
        // Coming back to the panel keeps the members on screen; only the first start shows the skeleton.
        if !hasReceivedMembers { isLoading = true }
        error = nil
        await service.startPublishing()
        // run() cancels this start when the last panel leaves. A start still waiting on CloudKit then must not
        // take over, and so cancel, the stream that a newer start has opened.
        guard !Task.isCancelled else { return }
        // startPublishing() keeps a failed first fetch to itself, and the skeleton would cover it for good.
        // Fetching here once more shows that failure as an error with Retry.
        if !hasReceivedMembers { await refresh() }
        let stream = service.familyLocations
        // withCheckedContinuation suspends start() entirely, releasing the
        // @MainActor so streamTask can run and deliver its first value.
        // Task.yield() spin-loops are unreliable on @MainActor in Swift Testing.
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            listen(to: stream, resumingOnFirstValue: cont)
        }
    }

    /// Follows `stream` in `streamTask`, resuming `cont` once, on the first list or when the stream ends.
    private func listen(
        to stream: AsyncStream<[FamilyMember]>,
        resumingOnFirstValue cont: CheckedContinuation<Void, Never>
    ) {
        // start() runs each time the panel appears; end the previous stream instead of
        // leaving it running where stop() can no longer reach it.
        streamTask?.cancel()
        streamTask = Task { [weak self] in
            var signaled = false
            for await updated in stream {
                guard !Task.isCancelled else { break }
                await self?.receive(updated)
                if !signaled {
                    signaled = true
                    cont.resume()
                }
            }
            // Resume in case the stream finished before yielding any value.
            if !signaled {
                cont.resume()
            }
        }
    }

    /// Shows a list that arrived from the stream, announcing anyone who just arrived somewhere.
    private func receive(_ updated: [FamilyMember]) async {
        let sorted = updated.sorted { $0.displayName < $1.displayName }
        // The detector remembers where everyone was, so it sees every list, announced or not.
        let arrivals = newArrivals(in: sorted)
        if let onArrival {
            for arrival in arrivals {
                Task { await onArrival(arrival.memberName, arrival.placeName) }
            }
        }
        members = sorted
        // A list that arrives (a push, a refresh) means CloudKit answers again.
        error = nil
        await saveForMenuBar(sorted)
        hasReceivedMembers = true
        isLoading = false
    }

    /// Keeps the family list live while at least one panel shows it; attach with `.task`.
    ///
    /// The dashboard card and the Family screen share this view model, and SwiftUI does not promise which of
    /// "the card went away" and "the screen appeared" comes first. With `start()` in `.task` and `stop()` in
    /// `onDisappear`, the card's late `stop()` could end the stream the screen had just opened, leaving it
    /// without updates and this device no longer publishing. Counting the panels inside `run()` means only the
    /// last one to leave stops the service, and a panel arriving while another is up reuses its stream.
    func run() async {
        activeRuns += 1
        if activeRuns == 1 {
            // Its own task, so a run that ends before the first family list arrives can still stop the service.
            runStart = Task { await self.start() }
        }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3600))
        }
        activeRuns -= 1
        guard activeRuns == 0 else { return }
        runStart?.cancel()
        runStart = nil
        await stop()
    }

    /// The Mac menu bar popover reads the family from the cache.
    private func saveForMenuBar(_ members: [FamilyMember]) async {
        try? await cache.saveLocations(members)
    }

    private func newArrivals(in members: [FamilyMember]) -> [ArrivalDetector.Arrival] {
        arrivalDetector.arrivals(in: members)
    }

    /// Shows the panel's error state when the service cannot run in this build (no CloudKit).
    /// - Returns: True when the panel is now showing that state and `start()` should stop.
    private func showUnavailableIfNeeded() -> Bool {
        guard let reason = service.unavailableReason else { return false }
        error = PanelError(title: "iCloud Unavailable", message: reason.localizedDescription, isRetryable: false)
        isLoading = false
        return true
    }

    func stop() async {
        streamTask?.cancel()
        streamTask = nil
        await service.stopPublishing()
    }

    func refresh() async {
        // A build that cannot run the service keeps showing why, instead of a retryable error.
        guard service.unavailableReason == nil else { return }
        do {
            _ = try await service.refresh()
            // A fetch that works again (Retry, pull to refresh) replaces the error with the members.
            error = nil
        } catch {
            self.error = PanelError(
                title: "Location Unavailable",
                message: error.localizedDescription,
                isRetryable: true,
            )
            // The panel shows the skeleton before the error, so leave the loading state or the error never shows.
            isLoading = false
        }
    }

    // MARK: - Computed helpers

    /// Returns true when at least one member has an unavailable/stale location.
    var hasUnavailableMembers: Bool {
        members.contains { $0.isStale }
    }
}
