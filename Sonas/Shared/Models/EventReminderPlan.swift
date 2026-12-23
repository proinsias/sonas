import Foundation

// MARK: - EventReminderPlan

/// The event reminders that should be waiting, worked out from the events on screen. The Mac schedules these
/// (`MacNotificationService.syncCalendarReminders`); the plan is shared code so it is tested on every platform.
enum EventReminderPlan {
    /// How long before an event its reminder fires.
    static let leadTime: TimeInterval = 15 * 60

    /// One reminder to schedule.
    struct Reminder: Equatable {
        /// Unique per event occurrence, so a refresh finds the reminder it scheduled before.
        let identifier: String
        let title: String
        let body: String
        let fireDate: Date
    }

    /// One reminder per timed event whose reminder time is still ahead.
    ///
    /// All-day events get none: their start is midnight, so the reminder used to fire at 11:45 the night before.
    /// Neither do events that start in under `leadTime`, whose reminder time has passed.
    ///
    /// ```swift
    /// let reminders = EventReminderPlan.reminders(for: events, now: .now)
    /// // reminders.first?.fireDate == the first timed event's start, minus 15 minutes
    /// ```
    static func reminders(for events: [CalendarEvent], now: Date) -> [Reminder] {
        events.compactMap { event in
            let fireDate = event.startDate.addingTimeInterval(-leadTime)
            guard !event.isAllDay, fireDate > now else { return nil }
            return Reminder(
                identifier: "calendar-\(event.id)",
                title: event.title,
                body: "Starts at \(event.startDate.formatted(date: .omitted, time: .shortened))",
                fireDate: fireDate
            )
        }
    }
}
