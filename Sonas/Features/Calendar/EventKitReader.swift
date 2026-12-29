#if !os(tvOS)
    @preconcurrency import EventKit
#endif
import Foundation

#if !os(tvOS)

    // MARK: - EventKitReader

    /// Reads the device's calendars off the main actor. `events(matching:)` is synchronous, and with several
    /// calendars it can take a noticeable moment; it used to run on the main thread at every refresh.
    actor EventKitReader {
        /// One store for the app's lifetime; while it exists, EventKit posts `EKEventStoreChanged`.
        private let store = EKEventStore()

        func requestAccess() async throws -> Bool {
            try await store.requestFullAccessToEvents()
        }

        func occurrences(from start: Date, to end: Date) -> [CalendarEvent] {
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            // An invitation the organiser cancelled stays in the calendar (struck through) until it is deleted;
            // it is not something to attend or be reminded of.
            let current = store.events(matching: predicate).filter { $0.status != .canceled }
            return current.map { event in
                CalendarEvent(
                    id: CalendarEvent.occurrenceID(
                        eventIdentifier: event.eventIdentifier,
                        calendarItemIdentifier: event.calendarItemIdentifier,
                        startDate: event.startDate
                    ),
                    title: event.title ?? "(No title)",
                    startDate: event.startDate,
                    endDate: event.endDate,
                    isAllDay: event.isAllDay,
                    calendarName: event.calendar?.title ?? "iCloud",
                    source: .iCloud,
                    attendees: event.attendees?.compactMap(\.name) ?? [],
                    calendarColorHex: nil,
                )
            }
        }
    }
#endif // !os(tvOS)
