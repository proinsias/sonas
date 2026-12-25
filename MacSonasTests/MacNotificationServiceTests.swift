import Foundation
@testable import MacSonas
import Testing
import UserNotifications

// MARK: - FakeNotificationCenter

/// Stands in for `UNUserNotificationCenter`: keeps the pending requests in memory, replacing one with the
/// same identifier the way the system does.
final class FakeNotificationCenter: NSObject, UserNotificationCenterProtocol, @unchecked Sendable {
    var delegate: UNUserNotificationCenterDelegate?
    var status: UNAuthorizationStatus = .authorized
    private(set) var requestedOptions: UNAuthorizationOptions?
    private(set) var categories: Set<UNNotificationCategory> = []
    private(set) var pending: [UNNotificationRequest] = []

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        requestedOptions = options
        return true
    }

    func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {
        self.categories = categories
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        status
    }

    func add(_ request: UNNotificationRequest) async throws {
        pending.removeAll { $0.identifier == request.identifier }
        pending.append(request)
    }

    func pendingNotificationRequests() async -> [UNNotificationRequest] {
        pending
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        pending.removeAll { identifiers.contains($0.identifier) }
    }
}

// MARK: - MacNotificationServiceTests

/// The notification switches live in `AppConfiguration.shared`, so these tests run one at a time and put the
/// switches back afterwards.
@Suite("Mac notifications", .serialized)
struct MacNotificationServiceTests {
    private static let calendarCategory = "com.sonas.calendar.upcoming"

    private func event(_ id: String, startsInHours hours: Double, allDay: Bool = false) -> CalendarEvent {
        let start = Date.now.addingTimeInterval(hours * 3600)
        return CalendarEvent(
            id: id, title: "Event \(id)", startDate: start, endDate: start.addingTimeInterval(3600),
            isAllDay: allDay, calendarName: "Home", source: .iCloud, attendees: [], calendarColorHex: nil
        )
    }

    /// Runs `body` with both notification switches set as given, then restores them.
    private func withSwitches(arrivals: Bool = true, events: Bool = true, _ body: () async throws -> Void)
        async rethrows {
        let config = AppConfiguration.shared
        let saved = (config.notifyArrivals, config.notifyEvents)
        config.notifyArrivals = arrivals
        config.notifyEvents = events
        defer {
            config.notifyArrivals = saved.0
            config.notifyEvents = saved.1
        }
        try await body()
    }

    private func pendingCalendarRequest(id: String, title: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.categoryIdentifier = Self.calendarCategory
        return UNNotificationRequest(identifier: id, content: content, trigger: nil)
    }

    // MARK: Permission and categories

    @Test
    func `given the app starts when categories are registered then permission is not asked`() async {
        let center = FakeNotificationCenter()
        let service = MacNotificationService(center: center)

        await service.register()

        #expect(center.requestedOptions == nil)
        #expect(Set(center.categories.map(\.identifier)) == ["com.sonas.location.arrival", Self.calendarCategory])
    }

    @Test
    func `given a switch is turned on when permission is asked then alerts sounds and badges are requested`() async {
        let center = FakeNotificationCenter()

        #expect(await MacNotificationService(center: center).requestAuthorization())
        #expect(center.requestedOptions == [.alert, .sound, .badge])
    }

    // MARK: Arrivals

    @Test
    func `given arrivals are on when a member arrives then a notification names them and the place`() async {
        let center = FakeNotificationCenter()
        let service = MacNotificationService(center: center)

        await withSwitches(arrivals: true) {
            await service.scheduleLocationArrival(memberName: "Alice", placeName: "Work")
        }

        #expect(center.pending.map(\.content.title) == ["Alice arrived"])
        #expect(center.pending.first?.content.body == "At Work")
    }

    @Test
    func `given notifications are not allowed when a member arrives then nothing is posted`() async {
        let center = FakeNotificationCenter()
        center.status = .denied

        await withSwitches(arrivals: true) {
            await MacNotificationService(center: center).scheduleLocationArrival(memberName: "Alice", placeName: "Work")
        }

        #expect(center.pending.isEmpty)
    }

    // MARK: Event reminders

    @Test
    func `given timed and all-day events when reminders sync then only the timed one is reminded`() async {
        let center = FakeNotificationCenter()

        await withSwitches(events: true) {
            await MacNotificationService(center: center).syncCalendarReminders(
                for: [event("dentist", startsInHours: 3), event("holiday", startsInHours: 10, allDay: true)]
            )
        }

        #expect(center.pending.map(\.identifier) == ["calendar-dentist"])
        #expect(center.pending.first?.content.title == "Event dentist")
    }

    @Test
    func `given a reminder for an event that was cancelled when reminders sync then it is removed`() async {
        let center = FakeNotificationCenter()
        try? await center.add(pendingCalendarRequest(id: "calendar-cancelled", title: "Cancelled"))
        let arrival = UNMutableNotificationContent()
        arrival.categoryIdentifier = "com.sonas.location.arrival"
        try? await center.add(UNNotificationRequest(identifier: "location-1", content: arrival, trigger: nil))

        await withSwitches(events: true) {
            await MacNotificationService(center: center).syncCalendarReminders(for: [event("kept", startsInHours: 2)])
        }

        #expect(Set(center.pending.map(\.identifier)) == ["calendar-kept", "location-1"])
    }

    @Test
    func `given an event that moved but kept its ID when reminders sync then the reminder moves too`() async {
        let center = FakeNotificationCenter()
        let service = MacNotificationService(center: center)

        await withSwitches(events: true) {
            await service.syncCalendarReminders(for: [event("moved", startsInHours: 2)])
            await service.syncCalendarReminders(for: [event("moved", startsInHours: 5)])
        }

        let fireDate = (center.pending.first?.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
        let expected = Date.now.addingTimeInterval(5 * 3600 - EventReminderPlan.leadTime)
        #expect(center.pending.map(\.identifier) == ["calendar-moved"])
        #expect(abs((fireDate ?? .distantPast).timeIntervalSince(expected)) < 60)
    }

    @Test
    func `given event reminders are off when reminders sync then nothing is scheduled`() async {
        let center = FakeNotificationCenter()

        await withSwitches(events: false) {
            await MacNotificationService(center: center).syncCalendarReminders(for: [event("a", startsInHours: 2)])
        }

        #expect(center.pending.isEmpty)
    }
}
