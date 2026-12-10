import XCTest

// MARK: - OpenSettingsUITests

/// Empty states that say "in Settings" carry a button that goes there.
@MainActor
final class OpenSettingsUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // No USE_MOCK_TASKS: the real Todoist service has no token on a fresh simulator, so the
        // Tasks panel shows "Connect Todoist".
        app.launchEnvironment = [
            "USE_MOCK_LOCATION": "1",
            "USE_MOCK_WEATHER": "1",
            "USE_MOCK_CALENDAR": "1",
            "USE_MOCK_PHOTOS": "1",
            "USE_MOCK_JAM": "1"
        ]
        app.launch()
    }

    func testConnectTodoistOffersOpenSettings() {
        let openSettings = app.buttons["Open Settings"].firstMatch
        XCTAssertTrue(
            openSettings.waitForExistence(timeout: 5),
            "The Connect Todoist empty state should offer an Open Settings button"
        )
        openSettings.tap()

        // Sheet title on iPhone, section title on iPad and Mac.
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: 5)
                || app.staticTexts["Settings"].waitForExistence(timeout: 2),
            "Open Settings should show the Settings screen"
        )
    }
}
