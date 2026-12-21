import Foundation

// MARK: - CalendarEvent

/// A single calendar event from either iCloud (EventKit) or Google Calendar REST.
struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let calendarName: String
    let source: CalendarSource
    /// Display names of attendees/invitees (may be empty for personal events)
    let attendees: [String]
    /// Colour hex string from the originating calendar (e.g., "#4A90E2")
    let calendarColorHex: String?
}

// MARK: - CalendarSource

/// The data source for a calendar event.
enum CalendarSource: String, Equatable {
    case iCloud
    case google = "Google"
}

// MARK: - Occurrence identity

extension CalendarEvent {
    /// A stable, unique id for one occurrence of an EventKit event.
    ///
    /// EventKit gives every occurrence of a repeating event the same `eventIdentifier`, so a daily event showed
    /// up twice in the 48-hour window under one id: SwiftUI's lists need unique ids, and both copies were marked
    /// "next". Adding the start time separates the occurrences and stays the same from one fetch to the next
    /// (a random UUID, the old fallback, changed every five minutes).
    ///
    /// ```swift
    /// let start = Date(timeIntervalSince1970: 60)
    /// CalendarEvent.occurrenceID(eventIdentifier: "ABC", calendarItemIdentifier: "X", startDate: start) // "ABC@60"
    /// ```
    static func occurrenceID(eventIdentifier: String?, calendarItemIdentifier: String, startDate: Date) -> String {
        "\(eventIdentifier ?? calendarItemIdentifier)@\(Int(startDate.timeIntervalSince1970))"
    }
}

// MARK: - Convenience computed properties

extension CalendarEvent {
    var isUpcoming: Bool {
        endDate > .now
    }

    var formattedTime: String {
        if isAllDay { return "All day" }
        return startDate.formatted(.dateTime.hour().minute())
    }

    var formattedDateRange: String {
        if isAllDay { return startDate.formatted(.dateTime.weekday(.wide).month().day()) }
        return startDate.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}
