import Foundation

// Building a snapshot needs the iPhone-side models (FamilyMember, CalendarEvent, WeatherSnapshot),
// so it lives apart from the Codable type itself: the watch complications target compiles only
// `WatchSnapshot.swift`.

extension WatchSnapshot {
    // MARK: Building

    /// Builds a snapshot from the iPhone's dashboard state.
    /// Carries the next `maxEvents` not-yet-ended events, soonest first.
    static func make(
        members: [FamilyMember],
        events: [CalendarEvent],
        weather: WeatherSnapshot?,
        useFahrenheit: Bool,
        now: Date = .now
    ) -> WatchSnapshot {
        let upcoming = events
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(maxEvents)
        return WatchSnapshot(
            members: members.prefix(maxMembers).map {
                Member(
                    id: $0.id,
                    name: $0.displayName,
                    placeName: $0.location?.placeName,
                    recordedAt: $0.location?.recordedAt
                )
            },
            events: upcoming.map {
                Event(title: $0.title, start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay)
            },
            weather: weather.map {
                Weather(
                    temperatureCelsius: $0.temperature,
                    symbolName: $0.conditionSymbolName,
                    conditionDescription: $0.conditionDescription
                )
            },
            useFahrenheit: useFahrenheit,
            updatedAt: now
        )
    }

    /// Refreshes events and weather but keeps the family list, which only the foreground app can fetch.
    /// Used by the background refresh; `weather` nil keeps the previous reading.
    ///
    /// `events` nil means the calendar fetch failed: the previous events that haven't ended are kept, and so is
    /// `updatedAt`, so the watch shows the agenda as old instead of an empty agenda marked fresh.
    func refreshed(
        events: [CalendarEvent]?,
        weather: WeatherSnapshot?,
        useFahrenheit: Bool,
        now: Date = .now
    ) -> WatchSnapshot {
        var next = Self.make(
            members: [], events: events ?? [], weather: weather, useFahrenheit: useFahrenheit, now: now
        )
        next.members = members
        if weather == nil { next.weather = self.weather }
        if events == nil {
            next.events = self.events.filter { $0.end > now }
            next.updatedAt = updatedAt
        }
        return next
    }
}
