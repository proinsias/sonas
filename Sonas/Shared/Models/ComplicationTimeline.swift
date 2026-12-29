import Foundation

// MARK: - ComplicationTimeline

/// Decides *when* a watch complication's content changes, so a whole stretch of the day can be
/// scheduled up front. WidgetKit then swaps entries at their dates without waking any code, which
/// keeps "next event" correct while the iPhone is out of reach. Kept free of WidgetKit so it can be
/// unit-tested.
enum ComplicationTimeline {
    /// Calendar data stays useful for a long time (the iPhone sends the next several events), so it
    /// only counts as stale after half a day.
    static let eventsStaleAfter: TimeInterval = 12 * 60 * 60
    /// Weather goes out of date much faster; a confident two-hour-old temperature is misleading.
    static let weatherStaleAfter: TimeInterval = 2 * 60 * 60

    /// Entries are laid out this far ahead; later changes need fresh data from the iPhone anyway.
    static let horizon: TimeInterval = 6 * 60 * 60
    /// Family locations go stale after 5 minutes and weather after 2 hours, so re-evaluate regularly.
    static let tick: TimeInterval = 15 * 60
    static let maxEntries = 48

    /// Every moment within the horizon at which what's on screen can change, soonest first,
    /// starting at `now`.
    static func dates(for snapshot: WatchSnapshot?, now: Date) -> [Date] {
        let limit = now.addingTimeInterval(horizon)
        var moments: Set<Date> = [now]

        var cursor = now.addingTimeInterval(tick)
        while cursor <= limit {
            moments.insert(cursor)
            cursor = cursor.addingTimeInterval(tick)
        }
        if let snapshot {
            for event in snapshot.events where event.end > now && event.end <= limit {
                // When an event ends, the following one becomes "next up".
                moments.insert(event.end)
            }
            // Calendar and weather data cross their staleness thresholds at known times. Each is aged from its
            // own update time: a background refresh can bring one without the other.
            let thresholds = [
                snapshot.updatedAt.addingTimeInterval(eventsStaleAfter + 1),
                (snapshot.weatherUpdatedAt ?? snapshot.updatedAt).addingTimeInterval(weatherStaleAfter + 1)
            ]
            for moment in thresholds where moment > now && moment <= limit {
                moments.insert(moment)
            }
        }
        return Array(moments.sorted().prefix(maxEntries))
    }
}
