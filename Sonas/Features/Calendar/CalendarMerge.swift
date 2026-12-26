import Foundation

// MARK: - CalendarMerge

/// How the device's own calendars and Google's combine into one agenda. Pure functions of their inputs, so the
/// rules are tested without EventKit or GoogleSignIn; `CalendarService` only gathers the two results.
enum CalendarMerge {
    /// The merged agenda, and whether Google's half is missing because its request failed.
    struct Outcome: Equatable {
        let events: [CalendarEvent]
        /// True when Google failed but the device's own events were shown on their own.
        let googleFailed: Bool
    }

    /// Combines the two fetches.
    ///
    /// - The device's calendars failing for lack of permission still shows the Google events when Google is
    ///   connected; only a user with no Google account sees the permission error. Any other device failure throws.
    /// - Google failing (offline, a server error, a refused token) keeps the device's own events and sets
    ///   `googleFailed`. It used to throw, which hid the device's events too. It still throws when the device has
    ///   nothing to show, so the panel says the refresh failed instead of "Nothing Scheduled".
    ///
    /// - Throws: the device's error, or Google's when there is nothing else to show.
    static func combine(
        iCloud: Result<[CalendarEvent], Error>,
        google: Result<[CalendarEvent], Error>,
        isGoogleConnected: Bool,
        now: Date
    ) throws -> Outcome {
        let ical: [CalendarEvent]
        switch iCloud {
        case let .success(events):
            ical = events
        case let .failure(error):
            guard isGoogleConnected, case CalendarServiceError.eventKitPermissionDenied = error else { throw error }
            ical = []
        }
        switch google {
        case let .success(gcal):
            return Outcome(events: merged(ical + gcal, now: now), googleFailed: false)
        case let .failure(error):
            let deviceOnly = merged(ical, now: now)
            guard !deviceOnly.isEmpty else { throw error }
            return Outcome(events: deviceOnly, googleFailed: true)
        }
    }

    /// Drops duplicates (the same title at the same start, as when one event is on both an iCloud and a Google
    /// calendar; the first copy wins), drops events that have ended, and sorts by start.
    static func merged(_ events: [CalendarEvent], now: Date) -> [CalendarEvent] {
        var seen = Set<String>()
        return events
            .filter { seen.insert("\($0.title)|\($0.startDate.timeIntervalSince1970)").inserted }
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
    }
}
