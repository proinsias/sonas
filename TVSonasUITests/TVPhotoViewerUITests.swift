import XCTest

// MARK: - TVPhotoViewerUITests

/// Play/Pause in the photo viewer starts and stops the slideshow; "Choose Album" is a visible button.
@MainActor
final class TVPhotoViewerUITests: XCTestCase {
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
            "USE_MOCK_JAM": "1"
        ]
    }

    /// Moves focus across the grid until the Photos tile has it, then opens it.
    private func openPhotoViewer() {
        app.launch()
        let photosPanel = app.buttons["PhotosPanel"]
        XCTAssertTrue(photosPanel.waitForExistence(timeout: 30))
        let directions: [XCUIRemote.Button] = [.right, .right, .down, .left, .left, .down, .right, .right]
        for direction in directions where !photosPanel.hasFocus {
            XCUIRemote.shared.press(direction)
        }
        XCTAssertTrue(photosPanel.hasFocus, "Focus should reach the Photos tile")
        XCUIRemote.shared.press(.select)
    }

    /// The detail screen's own identifier covers its children, so find the hint by its text.
    private var stateLabel: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Play/Pause:'")).firstMatch
    }

    func testPlayPauseStartsAndStopsTheSlideshow() {
        openPhotoViewer()

        XCTAssertTrue(stateLabel.waitForExistence(timeout: 20))
        XCTAssertTrue(stateLabel.label.contains("start slideshow"), "The slideshow starts paused")

        XCUIRemote.shared.press(.playPause)
        XCTAssertTrue(
            stateLabel.waitForLabel(containing: "pause slideshow"),
            "Play/Pause should start the slideshow"
        )

        XCUIRemote.shared.press(.playPause)
        XCTAssertTrue(
            stateLabel.waitForLabel(containing: "start slideshow"),
            "Play/Pause again should stop it"
        )
    }

    func testChooseAlbumIsAVisibleButton() {
        openPhotoViewer()

        XCTAssertTrue(
            app.buttons["Choose Album"].waitForExistence(timeout: 20),
            "Choose Album should be a button in the photo viewer"
        )
    }
}

private extension XCUIElement {
    /// Waits up to five seconds for the element's label to contain `text`.
    func waitForLabel(containing text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: self)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
}
