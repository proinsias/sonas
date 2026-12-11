import Foundation
@testable import Sonas
import Testing

// MARK: - NotificationPreferencesTests

/// Notifications are off until turned on, and turning one on is when the permission is asked for.
@MainActor
@Suite("Notification preferences")
struct NotificationPreferencesTests {
    private static func makeConfig() -> AppConfiguration {
        let suite = "NotificationPreferencesTests-\(UUID().uuidString)"
        return AppConfiguration(defaults: UserDefaults(suiteName: suite) ?? .standard)
    }

    @MainActor private final class AuthorizationSpy {
        private(set) var asked = 0
        let answer: Bool

        init(answer: Bool) {
            self.answer = answer
        }

        func authorize() async -> Bool {
            asked += 1
            return answer
        }
    }

    @Test(arguments: [NotificationKind.arrivals, .events])
    func `both switches start off`(kind: NotificationKind) {
        #expect(!NotificationPreferences.isEnabled(kind, in: Self.makeConfig()))
    }

    @Test(arguments: [NotificationKind.arrivals, .events])
    func `turning on asks for permission and keeps the switch on when it is granted`(kind: NotificationKind) async {
        let config = Self.makeConfig()
        let spy = AuthorizationSpy(answer: true)

        let result = await NotificationPreferences.set(kind, enabled: true, in: config, authorize: spy.authorize)

        #expect(result)
        #expect(spy.asked == 1)
        #expect(NotificationPreferences.isEnabled(kind, in: config))
    }

    @Test(arguments: [NotificationKind.arrivals, .events])
    func `turning on stays off when permission is refused`(kind: NotificationKind) async {
        let config = Self.makeConfig()
        let spy = AuthorizationSpy(answer: false)

        let result = await NotificationPreferences.set(kind, enabled: true, in: config, authorize: spy.authorize)

        #expect(!result)
        #expect(!NotificationPreferences.isEnabled(kind, in: config))
    }

    @Test(arguments: [NotificationKind.arrivals, .events])
    func `turning off never asks for permission`(kind: NotificationKind) async {
        let config = Self.makeConfig()
        let spy = AuthorizationSpy(answer: true)
        await NotificationPreferences.set(kind, enabled: true, in: config, authorize: spy.authorize)

        let result = await NotificationPreferences.set(kind, enabled: false, in: config, authorize: spy.authorize)

        #expect(!result)
        #expect(spy.asked == 1)
        #expect(!NotificationPreferences.isEnabled(kind, in: config))
    }

    @Test
    func `the two switches are independent`() async {
        let config = Self.makeConfig()

        await NotificationPreferences.set(.events, enabled: true, in: config) { true }

        #expect(NotificationPreferences.isEnabled(.events, in: config))
        #expect(!NotificationPreferences.isEnabled(.arrivals, in: config))
    }

    // MARK: Carrying over existing permission

    @Test
    func `existing permission and no choice turns both switches on`() async {
        let config = Self.makeConfig()

        await NotificationPreferences.adoptExistingPermission(in: config) { true }

        #expect(NotificationPreferences.isEnabled(.arrivals, in: config))
        #expect(NotificationPreferences.isEnabled(.events, in: config))
    }

    @Test
    func `no permission leaves both switches off`() async {
        let config = Self.makeConfig()

        await NotificationPreferences.adoptExistingPermission(in: config) { false }

        #expect(!NotificationPreferences.isEnabled(.arrivals, in: config))
        #expect(!NotificationPreferences.isEnabled(.events, in: config))
    }

    @Test
    func `a switch the user turned off stays off`() async {
        let config = Self.makeConfig()
        await NotificationPreferences.set(.events, enabled: false, in: config) { true }

        await NotificationPreferences.adoptExistingPermission(in: config) { true }

        #expect(!NotificationPreferences.isEnabled(.events, in: config), "An explicit off is a choice")
        #expect(!NotificationPreferences.isEnabled(.arrivals, in: config), "Nothing is carried over after a choice")
    }

    @Test
    func `the carry-over does not ask the system again once it has run`() async {
        let config = Self.makeConfig()
        await NotificationPreferences.adoptExistingPermission(in: config) { true }
        await NotificationPreferences.set(.arrivals, enabled: false, in: config) { true }
        let spy = AuthorizationSpy(answer: true)

        await NotificationPreferences.adoptExistingPermission(in: config, isAuthorized: spy.authorize)

        #expect(spy.asked == 0)
        #expect(!NotificationPreferences.isEnabled(.arrivals, in: config))
    }
}
