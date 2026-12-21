import Foundation
@testable import Sonas
import Testing

// MARK: - EventReminderPlanTests

@Suite("Event reminder plan")
struct EventReminderPlanTests {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func event(_ id: String, startsIn minutes: Double, allDay: Bool = false) -> CalendarEvent {
        let start = now.addingTimeInterval(minutes * 60)
        return CalendarEvent(
            id: id, title: "Event \(id)", startDate: start, endDate: start.addingTimeInterval(3600),
            isAllDay: allDay, calendarName: "Home", source: .iCloud, attendees: [], calendarColorHex: nil
        )
    }

    @Test
    func `given a timed event later today then its reminder fires 15 minutes before it starts`() {
        let reminders = EventReminderPlan.reminders(for: [event("a", startsIn: 120)], now: now)

        #expect(reminders.map(\.identifier) == ["calendar-a"])
        #expect(reminders.first?.fireDate == now.addingTimeInterval(105 * 60))
        #expect(reminders.first?.title == "Event a")
    }

    @Test
    func `given an all-day event then it gets no reminder the night before`() {
        #expect(EventReminderPlan.reminders(for: [event("holiday", startsIn: 600, allDay: true)], now: now).isEmpty)
    }

    @Test
    func `given an event starting in ten minutes then its reminder time has passed`() {
        #expect(EventReminderPlan.reminders(for: [event("soon", startsIn: 10)], now: now).isEmpty)
    }
}
