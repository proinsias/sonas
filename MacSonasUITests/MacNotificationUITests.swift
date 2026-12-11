import XCTest

@MainActor
final class MacNotificationUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment = [
            "USE_MOCK_LOCATION": "1",
            "USE_MOCK_WEATHER": "1",
            "USE_MOCK_CALENDAR": "1",
            "USE_MOCK_TASKS": "1",
            "USE_MOCK_PHOTOS": "1",
            "USE_MOCK_JAM": "1"
        ]
        app.launch()
    }

    /// Permission is asked for when a switch is first turned on, not at launch, so these tests only look at the
    /// switches and never flip them (that would raise the system prompt).
    func test_settings_hasASwitchForEachNotification() {
        app.typeKey(",", modifierFlags: .command)

        let arrivals = app.checkBoxes["Family arrivals"]
        let events = app.checkBoxes["Event reminders"]
        XCTAssertTrue(arrivals.waitForExistence(timeout: 5), "Settings should have a Family arrivals switch")
        XCTAssertTrue(events.exists, "Settings should have an Event reminders switch")
    }

    func test_notification_categories_registered() {
        // Verify via system settings or just check app state if exposed
    }
}
