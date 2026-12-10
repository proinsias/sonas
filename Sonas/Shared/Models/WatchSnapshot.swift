import Foundation

// MARK: - WatchSnapshot

/// A compact, Codable summary of the dashboard that the iPhone pushes to the Apple Watch
/// (WatchConnectivity application context). The watch never talks to Todoist/Google/CloudKit itself.
///
/// Dates are sent raw and staleness is computed on the watch at display time, so a snapshot that
/// is hours old is shown as such rather than looking fresh.
struct WatchSnapshot: Codable, Equatable {
    struct Member: Codable, Equatable, Identifiable {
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

    struct Event: Codable, Equatable {
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
    }

    struct Weather: Codable, Equatable {
        let temperatureCelsius: Double
        let symbolName: String
        let conditionDescription: String
    }

    /// At most `maxMembers` people (the watch shows a short list).
    var members: [Member]
    /// Upcoming events, soonest first, at most `maxEvents`. Carrying several (not just the next one)
    /// lets the watch — and its complications, which can't ask the iPhone for anything — move on to the
    /// following event by themselves when one ends, until the iPhone next syncs.
    var events: [Event]
    var weather: Weather?
    var useFahrenheit: Bool
    var updatedAt: Date

    static let maxMembers = 4
    static let maxEvents = 8

    /// Key under which the encoded snapshot travels in the WatchConnectivity context dictionary.
    static let contextKey = "sonas.watch.snapshot"

    init(members: [Member], events: [Event], weather: Weather?, useFahrenheit: Bool, updatedAt: Date) {
        self.members = members
        self.events = Array(events.prefix(Self.maxEvents))
        self.weather = weather
        self.useFahrenheit = useFahrenheit
        self.updatedAt = updatedAt
    }

    /// Convenience for a single known event (previews, tests).
    init(members: [Member], nextEvent: Event?, weather: Weather?, useFahrenheit: Bool, updatedAt: Date) {
        self.init(
            members: members,
            events: nextEvent.map { [$0] } ?? [],
            weather: weather,
            useFahrenheit: useFahrenheit,
            updatedAt: updatedAt
        )
    }

    // MARK: Content and freshness

    /// True when there is anything worth showing. A snapshot with only events, or only weather, counts;
    /// sending an empty one would replace the watch's last good data with nothing.
    var hasContent: Bool {
        !members.isEmpty || !events.isEmpty || weather != nil
    }

    /// How old the whole snapshot is. A stale snapshot is normal on a watch, so only `old` is a warning.
    enum Freshness: Equatable {
        case current
        case aging
        case old
    }

    /// Age below which nothing is shown, and the age at which the snapshot counts as `old`.
    static let agingAfter: TimeInterval = 15 * 60
    static let oldAfter: TimeInterval = 60 * 60

    func freshness(at date: Date = .now) -> Freshness {
        let age = date.timeIntervalSince(updatedAt)
        if age >= Self.oldAfter { return .old }
        return age > Self.agingAfter ? .aging : .current
    }

    // MARK: Events

    /// The first event that has not finished by `date` (so a running event counts as "next").
    func upcomingEvent(at date: Date = .now) -> Event? {
        events.first { $0.end > date }
    }

    /// The first event in `events`, ignoring the clock — what the iPhone considered next when it synced.
    var nextEvent: Event? {
        events.first
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case members, events, nextEvent, weather, useFahrenheit, updatedAt
    }

    /// Tolerates snapshots persisted by earlier versions, which stored a single `nextEvent`.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        members = try container.decode([Member].self, forKey: .members)
        if let events = try container.decodeIfPresent([Event].self, forKey: .events) {
            self.events = events
        } else if let legacy = try container.decodeIfPresent(Event.self, forKey: .nextEvent) {
            events = [legacy]
        } else {
            events = []
        }
        weather = try container.decodeIfPresent(Weather.self, forKey: .weather)
        useFahrenheit = try container.decode(Bool.self, forKey: .useFahrenheit)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(members, forKey: .members)
        try container.encode(events, forKey: .events)
        try container.encodeIfPresent(weather, forKey: .weather)
        try container.encode(useFahrenheit, forKey: .useFahrenheit)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    // MARK: Coding

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    static func decode(_ data: Data) throws -> WatchSnapshot {
        try JSONDecoder().decode(WatchSnapshot.self, from: data)
    }
}
