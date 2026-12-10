import XCTest

/// The home location sheet on Mac. It needs a Cancel button of its own: a Mac sheet has no other way out.
@MainActor
final class MacLocationSearchUITests: XCTestCase {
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

    /// Opens Settings (Cmd-,) and then the home location sheet. Settings persist between runs, so the button
    /// is "Set Home Location" the first time and "Change" afterwards.
    private func openLocationSearch() {
        app.typeKey(",", modifierFlags: .command)
        let setButton = app.buttons["Set Home Location"]
        let changeButton = app.buttons["Change home location"]
        XCTAssertTrue(setButton.waitForExistence(timeout: 5) || changeButton.waitForExistence(timeout: 2))
        (setButton.exists ? setButton : changeButton).click()
    }

    func test_cancel_closesTheLocationSearch() {
        openLocationSearch()
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3), "The sheet should have a Cancel button on Mac")

        cancel.click()

        XCTAssertFalse(cancel.waitForExistence(timeout: 2), "Cancel should close the sheet")
    }

    func test_choosingASuggestion_savesThePlace() {
        openLocationSearch()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.click()
        search.typeText("Cork")

        let suggestion = app.buttons["LocationSuggestion-cork-ie"]
        XCTAssertTrue(suggestion.waitForExistence(timeout: 3), "Typing should list matching places")
        suggestion.click()

        XCTAssertTrue(app.staticTexts["Cork, Ireland"].waitForExistence(timeout: 3))
    }
}
