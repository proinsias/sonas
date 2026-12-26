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
                    conditionDescription: $0.conditionDescription,
                    // A cached reading can be hours old; `updatedAt` below is only when this snapshot was built.
                    fetchedAt: $0.fetchedAt
                )
            },
            useFahrenheit: useFahrenheit,
            updatedAt: now
        )
    }

    /// Refreshes events and weather but keeps the family list, which only the foreground app can fetch.
    /// Used by the background refresh; `weather` nil keeps the previous reading, with its own fetch time, so the
    /// watch still ages it correctly.
    ///
    /// `events` nil means the calendar fetch failed: the previous events that haven't ended are kept, and so is
    /// `updatedAt`, so the watch shows the agenda as old instead of an empty agenda marked fresh.
    func refreshed(
        events: [CalendarEvent]?,
        weather: WeatherSnapshot?,
        useFahrenheit: Bool,
        now: Date = .now
    ) -> WatchSnapshot {
        Self.make(members: [], events: events ?? [], weather: weather, useFahrenheit: useFahrenheit, now: now)
            .carryingOver(from: self, membersKnown: false, eventsKnown: events != nil, now: now)
    }

    /// Fills in, from `previous` (the last snapshot sent), what this one doesn't know yet, instead of sending
    /// the watch an empty list marked fresh.
    ///
    /// - `membersKnown` false keeps the previous family list.
    /// - `eventsKnown` false keeps the previous events that haven't ended, and the previous `updatedAt`, so the
    ///   watch shows that agenda as old.
    /// - No weather keeps the previous reading, which carries its own fetch time.
    func carryingOver(
        from previous: WatchSnapshot?,
        membersKnown: Bool,
        eventsKnown: Bool,
        now: Date = .now
    ) -> WatchSnapshot {
        guard let previous else { return self }
        var next = self
        if !membersKnown { next.members = previous.members }
        if weather == nil, var kept = previous.weather {
            // A reading from an older version has no time of its own; it is as old as the snapshot it came in.
            kept.fetchedAt = previous.weatherUpdatedAt
            next.weather = kept
        }
        if !eventsKnown {
            next.events = previous.events.filter { $0.end > now }
            next.updatedAt = previous.updatedAt
        }
        return next
    }
}
