import XCTest

// MARK: - PhotoViewerUITests

/// Tapping the Photos card opens the viewer; Close returns to the dashboard.
@MainActor
final class PhotoViewerUITests: XCTestCase {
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

    /// The viewer's bar is titled "Photo N of 5"; N depends on how far the carousel had advanced.
    private var viewerBar: XCUIElement {
        app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Photo '")).firstMatch
    }

    private var gallery: XCUIElement {
        app.buttons["Photo gallery"]
    }

    /// The Photos card is below the fold on a phone.
    private func scrollToGallery() {
        var swipes = 0
        while !gallery.waitForExistence(timeout: 2), swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(gallery.exists, "The Photos card should be on the dashboard")
    }

    func testTappingThePhotosCardOpensTheViewerAndCloseDismissesIt() {
        scrollToGallery()

        gallery.tap()

        XCTAssertTrue(viewerBar.waitForExistence(timeout: 3), "The viewer should open")
        // Full screen means the bar sits under the status bar. A page sheet starts lower, with the
        // dashboard showing above it.
        XCTAssertLessThanOrEqual(viewerBar.frame.minY, 70, "The viewer should be full screen, not a sheet")
        let close = app.buttons["Close"]
        XCTAssertTrue(close.isHittable, "Close should be reachable")

        close.tap()

        XCTAssertFalse(viewerBar.waitForExistence(timeout: 2), "Close should dismiss the viewer")
    }
}
