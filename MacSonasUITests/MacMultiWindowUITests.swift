import XCTest

@MainActor
final class MacMultiWindowUITests: XCTestCase {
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

    /// The dashboard is one window: ⌘N does not open a second copy with its own view models and services.
    func test_singleWindow_commandNOpensNoSecondWindow() {
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        XCTAssertEqual(app.windows.count, 1)

        app.typeKey("n", modifierFlags: .command)

        XCTAssertFalse(app.menuBars.menuItems["New Window"].exists, "There is no New Window menu item")
        XCTAssertEqual(app.windows.count, 1, "⌘N should not open another window")
    }
}
