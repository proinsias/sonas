import Foundation

// Building a snapshot needs the iPhone-side models (FamilyMember, CalendarEvent, WeatherSnapshot),
// so it lives apart from the Codable type itself: the watch complications target compiles only
// `WatchSnapshot.swift`.

extension WatchSnapshot {
    // MARK: Building

    /// Builds a snapshot from the iPhone's dashboard state.
    /// The next event is the first not-yet-ended event, soonest first.
    static func make(
        members: [FamilyMember],
        events: [CalendarEvent],
        weather: WeatherSnapshot?,
        useFahrenheit: Bool,
        now: Date = .now
    ) -> WatchSnapshot {
        let next = events
            .filter { $0.endDate > now }
            .min { $0.startDate < $1.startDate }
        return WatchSnapshot(
            members: members.prefix(maxMembers).map {
                Member(
                    id: $0.id,
                    name: $0.displayName,
                    placeName: $0.location?.placeName,
                    recordedAt: $0.location?.recordedAt
                )
            },
            nextEvent: next.map {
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

}
