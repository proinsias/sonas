import Foundation

// MARK: - TodoistDueDate

/// Reads the `date` of a Todoist due date, which comes in three forms:
///
/// - `2026-12-24`: a whole day, read as that day's midnight in the device's time zone.
/// - `2026-12-24T16:30:00`: a "floating" time, the same clock time wherever the user is, read in the device's
///   time zone. Most timed tasks ("tomorrow at 4pm") look like this.
/// - `2026-12-24T16:30:00Z` (or with an offset): a fixed moment.
///
/// Only the last form parsed before, so a task due at a time had no date and was never shown as overdue.
enum TodoistDueDate {
    static func parse(_ string: String, timeZone: TimeZone = .current) -> Date? {
        if let fixed = try? Date(string, strategy: .iso8601) { return fixed }
        if let fixed = try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return fixed
        }
        let calendar = Calendar(identifier: .gregorian)
        let parts = string.split(separator: "T", maxSplits: 1)
        guard let datePart = parts.first else { return nil }
        let day = datePart.split(separator: "-").compactMap { Int($0) }
        guard day.count == 3 else { return nil }
        var components = DateComponents(
            calendar: calendar, timeZone: timeZone, year: day[0], month: day[1], day: day[2]
        )
        if parts.count == 2 {
            let time = parts[1].split(separator: ":").compactMap { Int($0) }
            guard time.count >= 2 else { return nil }
            components.hour = time[0]
            components.minute = time[1]
            components.second = time.count > 2 ? time[2] : 0
        }
        guard components.isValidDate(in: calendar) else { return nil }
        return components.date
    }
}
