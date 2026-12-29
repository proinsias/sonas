import Foundation

// MARK: - MenuBarSummary

/// What the Mac menu bar popover shows, worked out from cached data. Apart from `MenuBarState` so it can be
/// tested on any platform.
enum MenuBarSummary {
    /// How old the cached data may be before opening the popover fetches fresh data.
    static let maxAgeBeforeRefresh: TimeInterval = 120

    /// The first event that starts after `now` and within 24 hours, or nil. An event that has started is not
    /// "next", and nil is a real answer: it clears the popover's event. Timed events come first, as on the
    /// dashboard and the watch: an all-day event (which starts at midnight) shows only when no timed one is left.
    static func nextEvent(in events: [CalendarEvent], now: Date) -> CalendarEvent? {
        let horizon = now.addingTimeInterval(24 * 60 * 60)
        let coming = events.filter { $0.startDate > now && $0.startDate < horizon }
        let timed = coming.filter { !$0.isAllDay }
        return (timed.isEmpty ? coming : timed).min { $0.startDate < $1.startDate }
    }

    /// When the popover's data was last saved: the most recent of the caches' own save times. Nil when nothing
    /// has been cached, so the popover says nothing rather than "just now".
    static func lastUpdated(_ savedAt: [Date?]) -> Date? {
        savedAt.compactMap(\.self).max()
    }

    /// When the oldest of the data the popover fetches (events and weather) was saved, ignoring what was never
    /// saved. Nil when neither was. The refresh decision uses this rather than `lastUpdated`: the family list
    /// saves on every location update, and its newer time used to hide hour-old weather and events.
    static func oldestFetchedData(eventsSavedAt: Date?, weatherFetchedAt: Date?) -> Date? {
        [eventsSavedAt, weatherFetchedAt].compactMap(\.self).min()
    }

    /// Whether the cache is old enough, or empty, that opening the popover should fetch.
    static func needsRefresh(lastUpdated: Date?, now: Date) -> Bool {
        guard let lastUpdated else { return true }
        return now.timeIntervalSince(lastUpdated) > maxAgeBeforeRefresh
    }
}
