import XCTest

// MARK: - FamilyCardUITests

/// With many family members the dashboard card shows a few and "+N more"; it is not a scroll view of its own.
@MainActor
final class FamilyCardUITests: XCTestCase {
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
            "USE_MOCK_JAM": "1",
            "MOCK_LONG_LISTS": "1"
        ]
        app.launch()
    }

    private var moreLine: XCUIElement {
        app.staticTexts["18 more family members"]
    }

    func testFamilyCardShowsAFewMembersAndCountsTheRest() {
        XCTAssertTrue(moreLine.waitForExistence(timeout: 5), "The card should say how many members it left out")
        XCTAssertTrue(app.staticTexts["Alice: Dublin City Centre"].exists)
        let extras = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Member '"))
        XCTAssertEqual(extras.count, 0, "Members past the cap are not on the card")
    }

    func testFamilyCardHasNoScrollViewOfItsOwn() {
        XCTAssertTrue(moreLine.waitForExistence(timeout: 5))

        let card = app.otherElements["LocationPanel"]
        XCTAssertTrue(card.exists)
        XCTAssertEqual(card.scrollViews.count, 0, "The card should not scroll inside the dashboard's scroll view")
    }
}
