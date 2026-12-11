import XCTest

@MainActor
final class MacKeyboardShortcutUITests: XCTestCase {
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

    func test_keyboardShortcut_navigation() {
        // Cmd+2 -> Location
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Family"].waitForExistence(timeout: 5))

        // Cmd+3 -> Calendar
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Calendar"].waitForExistence(timeout: 5))

        // Cmd+1 -> Dashboard
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Sonas"].waitForExistence(timeout: 5))
    }

    func test_keyboardShortcut_refresh() {
        // Cmd+R
        app.typeKey("r", modifierFlags: .command)
        // Refresh is asynchronous, difficult to verify state change without mock control
        // but we can verify it doesn't crash.
    }

    /// The section shortcuts and Refresh All live in the system View menu; there is not a second one.
    func test_viewMenu_isTheSystemOneAndHoldsTheSections() {
        let viewMenus = app.menuBars.menuBarItems.matching(identifier: "View")
        XCTAssertEqual(viewMenus.count, 1, "There should be one View menu")

        viewMenus.firstMatch.click()
        XCTAssertTrue(app.menuBars.menuItems["Calendar"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.menuBars.menuItems["Refresh All"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    /// ⌘, opens the Settings window, not a section of the dashboard window. The Mac sidebar has no Settings row.
    func test_commandComma_opensTheSettingsWindow() {
        app.typeKey(",", modifierFlags: .command)

        XCTAssertTrue(app.windows["Settings"].waitForExistence(timeout: 5), "⌘, should open the Settings window")
        XCTAssertTrue(app.windows.count >= 2, "The dashboard window stays open behind it")
    }
}
