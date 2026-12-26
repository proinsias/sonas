import AppKit
import Foundation
import UserNotifications

protocol UserNotificationCenterProtocol {
    var delegate: UNUserNotificationCenterDelegate? { get set }
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func setNotificationCategories(_ categories: Set<UNNotificationCategory>)
    /// Whether Sonas may post notifications. A plain value, so a test double can answer it (the system's
    /// `UNNotificationSettings` has no public initialiser).
    func authorizationStatus() async -> UNAuthorizationStatus
    func add(_ request: UNNotificationRequest) async throws
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: UserNotificationCenterProtocol {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await notificationSettings().authorizationStatus
    }
}

protocol MacNotificationServiceProtocol: Sendable {
    func register() async
    func requestAuthorization() async -> Bool
    func isAuthorized() async -> Bool
    func cancelCalendarReminders() async
    func scheduleLocationArrival(memberName: String, placeName: String) async
    func syncCalendarReminders(for events: [CalendarEvent]) async
}

final class MacNotificationService: NSObject, MacNotificationServiceProtocol, @unchecked Sendable {
    static let shared = MacNotificationService()

    private var center: UserNotificationCenterProtocol
    /// Where the notification switches are read. Tests pass a throwaway one so they never write the real
    /// settings of the app that hosts them.
    private let config: AppConfiguration

    private enum Category {
        static let location = "com.sonas.location.arrival"
        static let calendar = "com.sonas.calendar.upcoming"
    }

    private enum Action {
        static let showMap = "show-map"
        static let openCalendar = "open-calendar"
    }

    init(
        center: UserNotificationCenterProtocol = UNUserNotificationCenter.current(),
        config: AppConfiguration = .shared
    ) {
        self.center = center
        self.config = config
        super.init()
        self.center.delegate = self
    }

    /// Registers the notification categories. It does not ask for permission: that waits until the user turns a
    /// notification on in Settings (`requestAuthorization()`).
    func register() async {
        // Register categories
        let locationAction = UNNotificationAction(
            identifier: Action.showMap,
            title: "Show on Map",
            options: .foreground
        )
        let locationCategory = UNNotificationCategory(
            identifier: Category.location,
            actions: [locationAction],
            intentIdentifiers: [],
            options: []
        )

        let calendarAction = UNNotificationAction(
            identifier: Action.openCalendar,
            title: "Open Calendar",
            options: .foreground
        )
        let calendarCategory = UNNotificationCategory(
            identifier: Category.calendar,
            actions: [calendarAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([locationCategory, calendarCategory])
    }

    /// Asks the system for permission to post notifications. False if the user says no, or said no before.
    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            SonasLogger.error(SonasLogger.app, "MacNotificationService: auth request failed", error: error)
            return false
        }
    }

    /// Whether macOS already lets Sonas post notifications, without asking.
    func isAuthorized() async -> Bool {
        let status = await center.authorizationStatus()
        return status == .authorized || status == .provisional
    }

    /// Drops event reminders that are already scheduled, for when the user turns them off.
    func cancelCalendarReminders() async {
        let pending = await center.pendingNotificationRequests()
        let ids = pending.filter { $0.content.categoryIdentifier == Category.calendar }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func scheduleLocationArrival(memberName: String, placeName: String) async {
        guard NotificationPreferences.isEnabled(.arrivals, in: config), await isAuthorized() else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(memberName) arrived"
        content.body = "At \(placeName)"
        content.categoryIdentifier = Category.location
        content.userInfo = ["section": AppSection.location.rawValue]
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "location-\(memberName)-\(Date.now.timeIntervalSince1970)",
            content: content,
            trigger: nil // Immediate
        )

        do {
            try await center.add(request)
        } catch {
            SonasLogger.error(
                SonasLogger.location,
                "MacNotificationService: failed to schedule location arrival",
                error: error
            )
        }
    }

    /// Makes the waiting event reminders match `events` (`EventReminderPlan`): adds the new ones, re-adds any
    /// whose title changed, and removes those for events that moved, were cancelled or are all-day.
    ///
    /// Each refresh used to add a reminder per event and remove none, so a moved or cancelled event still
    /// reminded at its old time, and an all-day event reminded at 11:45 the night before.
    func syncCalendarReminders(for events: [CalendarEvent]) async {
        guard NotificationPreferences.isEnabled(.events, in: config), await isAuthorized() else { return }
        let wanted = EventReminderPlan.reminders(for: events, now: .now)
        let pending = await center.pendingNotificationRequests()
            .filter { $0.content.categoryIdentifier == Category.calendar }
        let wantedIDs = Set(wanted.map(\.identifier))
        let stale = pending.map(\.identifier).filter { !wantedIDs.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
        // A Google event keeps its ID when it moves, so a reminder with the same ID and title can still be at
        // the old time: compare the body (which names the start time) and the trigger date too.
        let pendingByID = Dictionary(pending.map { ($0.identifier, ReminderKey($0)) }) { first, _ in first }
        for reminder in wanted where pendingByID[reminder.identifier] != ReminderKey(reminder) {
            await add(reminder)
        }
    }

    /// What decides whether a waiting reminder still matches the plan.
    private struct ReminderKey: Equatable {
        let title: String
        let body: String
        let fireComponents: DateComponents?

        init(_ request: UNNotificationRequest) {
            title = request.content.title
            body = request.content.body
            fireComponents = (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents
        }

        init(_ reminder: EventReminderPlan.Reminder) {
            title = reminder.title
            body = reminder.body
            fireComponents = MacNotificationService.triggerComponents(for: reminder.fireDate)
        }
    }

    /// The trigger components a reminder is scheduled with (local time, to the second).
    private static func triggerComponents(for date: Date) -> DateComponents {
        Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }

    /// Schedules one reminder; one with the same identifier is replaced.
    private func add(_ reminder: EventReminderPlan.Reminder) async {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.categoryIdentifier = Category.calendar
        content.userInfo = ["section": AppSection.calendar.rawValue]
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: reminder.identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(
                dateMatching: Self.triggerComponents(for: reminder.fireDate), repeats: false
            )
        )

        do {
            try await center.add(request)
        } catch {
            SonasLogger.error(
                SonasLogger.calendar,
                "MacNotificationService: failed to schedule calendar reminder",
                error: error
            )
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension MacNotificationService: UNUserNotificationCenterDelegate {
    /// Shows the banner while Sonas is the active app. Without this macOS drops notifications for the frontmost
    /// app, and the dashboard opens full screen, so reminders and arrivals went unseen while it was on show.
    func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let sectionRaw = userInfo["section"] as? String,
           let section = AppSection(rawValue: sectionRaw) {
            DispatchQueue.main.async {
                // The window may be closed, so the section waits until there is a window to show it.
                PendingNavigation.section = section

                // Bring app to front
                NSApplication.shared.activate(ignoringOtherApps: true)

                // Open the window (the menu bar item hears this) and deliver the section.
                NotificationCenter.default.post(name: .sonasWindowOpenRequested, object: nil)
            }
        }
        completionHandler()
    }
}

// MARK: - PendingNavigation

/// A section a clicked notification asked for, held until the dashboard window can show it.
@MainActor
enum PendingNavigation {
    static var section: AppSection?

    /// Posts the waiting navigation request, if any. It is posted on the next turn of the run loop so the
    /// window's views are listening by then.
    static func deliver() {
        guard let target = section else { return }
        section = nil
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .sonasNavigationRequested, object: target)
        }
    }
}
