import Foundation

// MARK: - WatchSnapshot

/// A compact, Codable summary of the dashboard that the iPhone pushes to the Apple Watch
/// (WatchConnectivity application context). The watch never talks to Todoist/Google/CloudKit itself.
///
/// Dates are sent raw and staleness is computed on the watch at display time, so a snapshot that
/// is hours old is shown as such rather than looking fresh.
struct WatchSnapshot: Codable, Equatable, Sendable {
    struct Member: Codable, Equatable, Identifiable, Sendable {
        let id: String
        let name: String
        /// Reverse-geocoded place, nil when never located.
        let placeName: String?
        let recordedAt: Date?

        /// Same 5-minute freshness rule as `LocationSnapshot.isStale`.
        func isStale(now: Date = .now) -> Bool {
            guard let recordedAt else { return true }
            return now.timeIntervalSince(recordedAt) >= 300
        }
    }

    struct Event: Codable, Equatable, Sendable {
        let title: String
        let start: Date
        let isAllDay: Bool
    }

    struct Weather: Codable, Equatable, Sendable {
        let temperatureCelsius: Double
        let symbolName: String
        let conditionDescription: String
    }

    /// At most `maxMembers` people (the watch shows a short list).
    var members: [Member]
    var nextEvent: Event?
    var weather: Weather?
    var useFahrenheit: Bool
    var updatedAt: Date

    static let maxMembers = 4

    /// Key under which the encoded snapshot travels in the WatchConnectivity context dictionary.
    static let contextKey = "sonas.watch.snapshot"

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
            nextEvent: next.map { Event(title: $0.title, start: $0.startDate, isAllDay: $0.isAllDay) },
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

    // MARK: Coding

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    static func decode(_ data: Data) throws -> WatchSnapshot {
        try JSONDecoder().decode(WatchSnapshot.self, from: data)
    }
}
