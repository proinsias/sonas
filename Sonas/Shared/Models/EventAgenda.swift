import Foundation

// MARK: - AgendaItem

/// One line of the grouped event list: a day header or an event.
enum AgendaItem: Equatable, Identifiable {
    case header(day: Date, title: String)
    case event(CalendarEvent)

    var id: String {
        switch self {
        case let .header(day, _): "header-\(day.timeIntervalSinceReferenceDate)"
        case let .event(event): event.id
        }
    }
}

// MARK: - EventAgenda

/// Groups events under "Today", "Tomorrow" and weekday headers, and says which one is up next.
/// Pure functions of their inputs so the grouping is testable without a view.
enum EventAgenda {
    /// Within this long of its start, the next event gets an "in N min" badge.
    static let badgeWindow: TimeInterval = 60 * 60

    /// Events sorted by start and grouped by the day they start, or under today when they started on an earlier
    /// day and are still running. `rowBudget` caps the number of lines, headers included; a header is never left
    /// without an event under it.
    static func items(
        for events: [CalendarEvent],
        now: Date,
        calendar: Calendar = .current,
        rowBudget: Int? = nil,
    ) -> [AgendaItem] {
        var items: [AgendaItem] = []
        var currentDay: Date?
        for event in events.sorted(by: { $0.startDate < $1.startDate }) {
            // A multi-day event or one across midnight is fetched while it runs. Under the day it started, it
            // got that past day's weekday name, which reads as next week, above "Today".
            let day = max(calendar.startOfDay(for: event.startDate), calendar.startOfDay(for: now))
            if day != currentDay {
                items.append(.header(day: day, title: dayTitle(for: day, now: now, calendar: calendar)))
                currentDay = day
            }
            items.append(.event(event))
        }
        guard let rowBudget else { return items }
        var capped = Array(items.prefix(max(rowBudget, 0)))
        if case .header = capped.last { capped.removeLast() }
        return capped
    }

    static func dayTitle(for date: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Tomorrow"
        }
        let base = Date.FormatStyle(
            locale: calendar.locale ?? .current,
            calendar: calendar,
            timeZone: calendar.timeZone,
        )
        return date.formatted(base.weekday(.wide))
    }

    /// The first timed event that has not ended. All-day events are never "next".
    static func nextEvent(in events: [CalendarEvent], now: Date) -> CalendarEvent? {
        let pending = events.filter { !$0.isAllDay && $0.endDate > now }
        return pending.min { $0.startDate < $1.startDate }
    }

    /// "Now" while the event runs, "in N min" within `badgeWindow` of its start, otherwise nil.
    static func badge(for event: CalendarEvent, now: Date) -> String? {
        guard !event.isAllDay, event.endDate > now else { return nil }
        if event.startDate <= now { return "Now" }
        let seconds = event.startDate.timeIntervalSince(now)
        guard seconds <= badgeWindow else { return nil }
        return "in \(Int((seconds / 60).rounded(.up))) min"
    }
}

// MARK: - Loading placeholders

extension CalendarEvent {
    /// Stand-in events for a loading skeleton: three timed events later today, the first with attendees so the
    /// two-line row height is drawn. They go through `EventAgenda` like real ones, so the skeleton has the same
    /// header-and-rows shape as the loaded card.
    static func placeholders(now: Date) -> [CalendarEvent] {
        (1 ... 3).map { hour in
            CalendarEvent(
                id: "placeholder-\(hour)",
                title: "Placeholder event title",
                startDate: now.addingTimeInterval(TimeInterval(hour) * 3600),
                endDate: now.addingTimeInterval(TimeInterval(hour) * 3600 + 1800),
                isAllDay: false,
                calendarName: "Calendar",
                source: .iCloud,
                attendees: hour == 1 ? ["Alex Sample", "Sam Sample"] : [],
                calendarColorHex: nil
            )
        }
    }
}
