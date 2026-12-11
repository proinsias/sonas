import XCTest

// MARK: - PhoneKeyboardShortcutsUITests

/// On an iPhone with a keyboard, ⌘1 to ⌘7 open the sections and ⌘, opens Settings. The iPad shell has its own
/// handlers; this is the phone's stack.
@MainActor
final class PhoneKeyboardShortcutsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        if UIDevice.current.userInterfaceIdiom == .pad {
            throw XCTSkip("The iPad shell handles these shortcuts; see IPadLayoutUITests")
        }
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
        XCTAssertTrue(app.navigationBars["Sonas"].waitForExistence(timeout: 5), "The dashboard should be showing")
    }

    func testCommandNumberKeysOpenSectionsAndCommandOneReturnsToTheDashboard() {
        app.typeKey("5", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Tasks"].waitForExistence(timeout: 3), "⌘5 should open Tasks")

        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 3), "⌘3 should open Calendar")

        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.navigationBars["Sonas"].waitForExistence(timeout: 3), "⌘1 should return to the dashboard")
    }

    func testCommandCommaOpensSettings() {
        app.typeKey(",", modifierFlags: .command)

        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3), "⌘, should open Settings")
    }
}
