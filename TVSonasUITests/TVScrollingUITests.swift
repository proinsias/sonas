import XCTest

// MARK: - TVScrollingUITests

/// The Calendar detail list holds only read-only rows. A scroll view on Apple TV scrolls only while
/// something in it can take focus, so the rows must be focusable.
@MainActor
final class TVScrollingUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment = [
            "USE_MOCK_WEATHER": "1",
            "USE_MOCK_CALENDAR": "1",
            "USE_MOCK_LOCATION": "1",
            "USE_MOCK_TASKS": "1",
            "USE_MOCK_PHOTOS": "1",
            "USE_MOCK_JAM": "1",
            "MOCK_LONG_LISTS": "1"
        ]
    }

    func testCalendarDetailScrollsToTheLastEventWithTheRemote() async {
        app.launch()

        let weatherPanel = app.buttons["WeatherPanel"]
        XCTAssertTrue(weatherPanel.waitForExistence(timeout: 30))
        let hasFocus = NSPredicate(format: "hasFocus == true")
        await fulfillment(of: [expectation(for: hasFocus, evaluatedWith: weatherPanel)], timeout: 10)

        XCUIRemote.shared.press(.right)
        XCUIRemote.shared.press(.select)

        XCTAssertTrue(
            app.staticTexts["Family Dinner"].waitForExistence(timeout: 20),
            "The Calendar detail screen should list the first event"
        )

        // 20 events in the mock (2 fixed and 18 extra): well past what fits on screen.
        for _ in 0 ..< 20 {
            XCUIRemote.shared.press(.down)
        }

        XCTAssertTrue(
            app.staticTexts["Event 18"].waitForExistence(timeout: 10),
            "Pressing Down should scroll the list to its last event"
        )
    }
}
