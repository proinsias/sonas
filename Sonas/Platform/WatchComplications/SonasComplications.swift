import SwiftUI
import WidgetKit

// MARK: - Entry

/// One point in a complication's timeline: the latest snapshot as of `date`.
struct ComplicationEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchSnapshot?

    /// Data older than this is treated as missing: a complication that confidently shows a
    /// two-day-old "next event" is worse than one that says it needs a sync.
    static let staleAfter: TimeInterval = 2 * 60 * 60

    var isStale: Bool {
        guard let snapshot else { return true }
        return date.timeIntervalSince(snapshot.updatedAt) > Self.staleAfter
    }

    /// The upcoming event, unless it has already finished by `date`.
    var event: WatchSnapshot.Event? {
        guard !isStale, let event = snapshot?.nextEvent, event.end > date else { return nil }
        return event
    }

    var weather: WatchSnapshot.Weather? {
        isStale ? nil : snapshot?.weather
    }

    var members: [WatchSnapshot.Member] {
        isStale ? [] : (snapshot?.members ?? [])
    }

    func temperature(_ celsius: Double) -> String {
        TemperatureFormat.string(celsius: celsius, useFahrenheit: snapshot?.useFahrenheit ?? false)
    }
}

// MARK: - Provider

/// Reads the snapshot the watch app saved in the App Group. Refreshes at least every 15 minutes, and
/// sooner when the shown event ends (so "next event" moves on), and whenever the watch app receives
/// new data from the iPhone (it calls `WidgetCenter.reloadAllTimelines()`).
struct SnapshotProvider: TimelineProvider {
    func placeholder(in _: Context) -> ComplicationEntry {
        ComplicationEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (ComplicationEntry) -> Void) {
        let snapshot = context.isPreview ? WatchSnapshot.sample : WatchSnapshotStorage.load()
        completion(ComplicationEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in _: Context, completion: @escaping (Timeline<ComplicationEntry>) -> Void) {
        let now = Date.now
        let entry = ComplicationEntry(date: now, snapshot: WatchSnapshotStorage.load())
        var refresh = now.addingTimeInterval(15 * 60)
        if let end = entry.event?.end, end > now { refresh = min(refresh, end) }
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

// MARK: - Next event

struct NextEventComplication: Widget {
    let kind = "SonasNextEvent"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            NextEventView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Next Event")
        .description("The next event on the family calendar.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular, .accessoryCorner])
    }
}

private struct NextEventView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Next up", systemImage: "calendar")
                    .font(.caption2)
                    .widgetAccentable()
                if let event = entry.event {
                    Text(event.title)
                        .font(.headline)
                        .lineLimit(2)
                    Text(timeText(event))
                        .font(.caption)
                } else {
                    Text(entry.isStale ? "Open Sonas to sync" : "Nothing scheduled")
                        .font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            if let event = entry.event {
                Label("\(event.title) \(timeText(event))", systemImage: "calendar")
            } else {
                Label("No events", systemImage: "calendar")
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                if let event = entry.event, !event.isAllDay {
                    VStack(spacing: 0) {
                        Image(systemName: "calendar").font(.caption2).widgetAccentable()
                        Text(event.start, format: .dateTime.hour().minute())
                            .font(.caption.weight(.semibold))
                            .minimumScaleFactor(0.6)
                    }
                } else {
                    Image(systemName: entry.event == nil ? "calendar.badge.checkmark" : "calendar")
                        .font(.title3)
                        .widgetAccentable()
                }
            }
        case .accessoryCorner:
            Image(systemName: "calendar")
                .font(.title3)
                .widgetAccentable()
                .widgetLabel(entry.event.map { "\($0.title) \(timeText($0))" } ?? "No events")
        default:
            EmptyView()
        }
    }

    private func timeText(_ event: WatchSnapshot.Event) -> String {
        event.isAllDay ? "all day" : event.start.formatted(.dateTime.hour().minute())
    }
}

// MARK: - Weather

struct WeatherComplication: Widget {
    let kind = "SonasWeather"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            WeatherView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Weather")
        .description("Current conditions at home.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

private struct WeatherView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                if let weather = entry.weather {
                    VStack(spacing: 0) {
                        Image(systemName: weather.symbolName).font(.caption).widgetAccentable()
                        Text(entry.temperature(weather.temperatureCelsius))
                            .font(.system(.body, design: .rounded).weight(.semibold))
                    }
                } else {
                    Image(systemName: "cloud.sun").widgetAccentable()
                }
            }
        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: entry.weather?.symbolName ?? "cloud.sun")
                    .font(.title2)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.weather.map { entry.temperature($0.temperatureCelsius) } ?? "--°")
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                    Text(entry.weather?.conditionDescription ?? "Open Sonas to sync")
                        .font(.caption)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
        case .accessoryInline:
            if let weather = entry.weather {
                Label("\(entry.temperature(weather.temperatureCelsius)) \(weather.conditionDescription)",
                      systemImage: weather.symbolName)
            } else {
                Label("Weather", systemImage: "cloud.sun")
            }
        case .accessoryCorner:
            Image(systemName: entry.weather?.symbolName ?? "cloud.sun")
                .font(.title3)
                .widgetAccentable()
                .widgetLabel(entry.weather.map { entry.temperature($0.temperatureCelsius) } ?? "--°")
        default:
            EmptyView()
        }
    }
}

// MARK: - Family

struct FamilyComplication: Widget {
    let kind = "SonasFamily"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            FamilyView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Family")
        .description("Where everyone is.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

private struct FamilyView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ComplicationEntry

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("Family", systemImage: "location.fill")
                    .font(.caption2)
                    .widgetAccentable()
                if entry.members.isEmpty {
                    Text(entry.isStale ? "Open Sonas to sync" : "No locations")
                        .font(.caption)
                } else {
                    ForEach(entry.members.prefix(3)) { member in
                        HStack(spacing: 4) {
                            Text(member.name).font(.caption.weight(.semibold)).lineLimit(1)
                            Spacer(minLength: 2)
                            Text(place(member)).font(.caption2).lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            if let first = entry.members.first {
                Label("\(first.name): \(place(first))", systemImage: "location.fill")
            } else {
                Label("Family", systemImage: "location.fill")
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: "person.2.fill").font(.caption).widgetAccentable()
                    Text("\(entry.members.filter { !$0.isStale(now: entry.date) }.count)/\(entry.members.count)")
                        .font(.caption.weight(.semibold))
                }
            }
        default:
            EmptyView()
        }
    }

    /// Place name, or "Last seen" wording once the location is stale.
    private func place(_ member: WatchSnapshot.Member) -> String {
        member.isStale(now: entry.date) ? "Unknown" : (member.placeName ?? "Unknown")
    }
}

// MARK: - Bundle

@main
struct SonasComplications: WidgetBundle {
    var body: some Widget {
        NextEventComplication()
        WeatherComplication()
        FamilyComplication()
    }
}

// MARK: - Sample data (placeholders and previews)

extension WatchSnapshot {
    static let sample = WatchSnapshot(
        members: [
            .init(id: "1", name: "Alice", placeName: "Home", recordedAt: .now),
            .init(id: "2", name: "Bob", placeName: "School", recordedAt: .now)
        ],
        nextEvent: .init(
            title: "Soccer practice",
            start: .now.addingTimeInterval(5400),
            end: .now.addingTimeInterval(9000),
            isAllDay: false
        ),
        weather: .init(temperatureCelsius: 21, symbolName: "cloud.sun.fill", conditionDescription: "Partly cloudy"),
        useFahrenheit: false,
        updatedAt: .now
    )
}

#Preview("Next event", as: .accessoryRectangular) {
    NextEventComplication()
} timeline: {
    ComplicationEntry(date: .now, snapshot: .sample)
}

#Preview("Weather", as: .accessoryCircular) {
    WeatherComplication()
} timeline: {
    ComplicationEntry(date: .now, snapshot: .sample)
}

#Preview("Family", as: .accessoryRectangular) {
    FamilyComplication()
} timeline: {
    ComplicationEntry(date: .now, snapshot: .sample)
}
