import XCTest

// MARK: - TasksUndoUITests

/// Completing a task shows an Undo toast for a few seconds before Todoist is told; Undo brings it back.
/// The completion button is a 44 pt target.
@MainActor
final class TasksUndoUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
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

    private var completeButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mark 'Buy groceries'")).firstMatch
    }

    /// The Tasks card is below the fold on a phone.
    private func scrollToCompleteButton() {
        var swipes = 0
        while !completeButton.waitForExistence(timeout: 2), swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(completeButton.exists, "The mock task 'Buy groceries' should be on the dashboard")
    }

    func testCompletionButtonIsAtLeast44Points() {
        scrollToCompleteButton()

        XCTAssertGreaterThanOrEqual(completeButton.frame.height, 44)
        XCTAssertGreaterThanOrEqual(completeButton.frame.width, 44)
    }

    func testCompletingATaskOffersUndoAndUndoRestoresIt() {
        scrollToCompleteButton()

        completeButton.tap()

        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3), "Completing a task should offer Undo")
        XCTAssertFalse(completeButton.exists, "The task leaves the list straight away")

        undo.tap()

        XCTAssertTrue(completeButton.waitForExistence(timeout: 3), "Undo should put the task back")
        XCTAssertFalse(undo.exists)
    }
}
