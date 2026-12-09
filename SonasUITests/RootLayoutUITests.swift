import UIKit
import XCTest

// MARK: - RootLayoutUITests

/// A large iPhone in landscape is regular width but compact height. It must keep the phone layout
/// (no sidebar), and rotating must not rebuild the navigation stack: a pushed detail screen stays.
@MainActor
final class RootLayoutUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("Rotation layout test needs an iPhone simulator (Pro Max for regular width)")
        }
        XCUIDevice.shared.orientation = .portrait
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

    override func tearDownWithError() throws {
        // Orientation persists on the simulator; leave it upright for the other UI tests.
        XCUIDevice.shared.orientation = .portrait
    }

    func testLandscapeKeepsPhoneLayout() {
        // The "Show all" chevrons exist only in the phone layout; the sidebar shell has none.
        XCTAssertTrue(app.buttons["Show all Calendar"].waitForExistence(timeout: 5), "Portrait shows the phone layout")

        XCUIDevice.shared.orientation = .landscapeLeft

        XCTAssertTrue(
            app.buttons["Show all Calendar"].waitForExistence(timeout: 5),
            "Landscape keeps the phone layout"
        )
        XCTAssertFalse(app.descendants(matching: .any)["Sidebar"].exists, "Landscape must not show the sidebar")
    }

    func testPushedDetailSurvivesRotation() {
        let showCalendar = app.buttons["Show all Calendar"]
        XCTAssertTrue(showCalendar.waitForExistence(timeout: 5))
        showCalendar.tap()
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 5))

        XCUIDevice.shared.orientation = .landscapeLeft

        XCTAssertTrue(
            app.navigationBars["Calendar"].waitForExistence(timeout: 5),
            "The pushed Calendar screen survives rotation to landscape"
        )

        XCUIDevice.shared.orientation = .portrait

        XCTAssertTrue(
            app.navigationBars["Calendar"].waitForExistence(timeout: 5),
            "The pushed Calendar screen survives rotation back to portrait"
        )
    }
}
