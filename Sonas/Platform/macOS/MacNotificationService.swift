import AppKit
import Foundation
import UserNotifications

protocol UserNotificationCenterProtocol {
    var delegate: UNUserNotificationCenterDelegate? { get set }
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func setNotificationCategories(_ categories: Set<UNNotificationCategory>)
    func notificationSettings() async -> UNNotificationSettings
    func add(_ request: UNNotificationRequest) async throws
    func pendingNotificationRequests() async -> [UNNotificationRequest]
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: UserNotificationCenterProtocol {}

protocol MacNotificationServiceProtocol: Sendable {
    func register() async
    func requestAuthorization() async -> Bool
    func isAuthorized() async -> Bool
    func cancelCalendarReminders() async
    func scheduleLocationArrival(memberName: String, placeName: String) async
    func scheduleCalendarReminder(eventTitle: String, startDate: Date) async
}

final class MacNotificationService: NSObject, MacNotificationServiceProtocol, @unchecked Sendable {
    static let shared = MacNotificationService()

    private var center: UserNotificationCenterProtocol

    private enum Category {
        static let location = "com.sonas.location.arrival"
        static let calendar = "com.sonas.calendar.upcoming"
    }

    private enum Action {
        static let showMap = "show-map"
        static let openCalendar = "open-calendar"
    }

    init(center: UserNotificationCenterProtocol = UNUserNotificationCenter.current()) {
        self.center = center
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
        let status = await center.notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }

    /// Drops event reminders that are already scheduled, for when the user turns them off.
    func cancelCalendarReminders() async {
        let pending = await center.pendingNotificationRequests()
        let ids = pending.filter { $0.content.categoryIdentifier == Category.calendar }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func scheduleLocationArrival(memberName: String, placeName: String) async {
        guard NotificationPreferences.isEnabled(.arrivals, in: .shared) else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        else { return }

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

    func scheduleCalendarReminder(eventTitle: String, startDate: Date) async {
        guard NotificationPreferences.isEnabled(.events, in: .shared) else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        else { return }

        let content = UNMutableNotificationContent()
        content.title = "Upcoming Event"
        content.body = eventTitle
        content.categoryIdentifier = Category.calendar
        content.userInfo = ["section": AppSection.calendar.rawValue]
        content.sound = .default

        // Fire 15 minutes before
        let triggerDate = startDate.addingTimeInterval(-15 * 60)
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: triggerDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)

        let request = UNNotificationRequest(
            identifier: "calendar-\(eventTitle)-\(startDate.timeIntervalSince1970)",
            content: content,
            trigger: trigger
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
