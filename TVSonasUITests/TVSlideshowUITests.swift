import XCTest

// MARK: - TVSlideshowUITests (T030)

@MainActor
final class TVSlideshowUITests: XCTestCase {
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

    // MARK: - Scenario 1: Photos panel present with mock data

    func testPhotosPanelPresentWithMockData() {
        app.launch()

        // Wait for dashboard to settle by checking first focusable element
        XCTAssertTrue(
            app.buttons["WeatherPanel"].waitForExistence(timeout: 30),
            "WeatherPanel should be visible"
        )

        XCTAssertTrue(
            app.buttons["PhotosPanel"].waitForExistence(timeout: 10),
            "PhotosPanel should be visible on the dashboard"
        )
    }

    // MARK: - Scenario 2: Slideshow auto-advances

    /// The tile's value reads "Photo <n> of <count>"; the slideshow advances every 10 seconds.
    func testSlideshowAutoAdvances() {
        app.launch()

        XCTAssertTrue(
            app.buttons["WeatherPanel"].waitForExistence(timeout: 30),
            "WeatherPanel should be visible"
        )
        let panel = app.buttons["PhotosPanel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "PhotosPanel should be visible on the dashboard")

        // Wait for the album to load (a count above 0): before that the value goes from "of 0" to "of 5" without
        // the slideshow moving, which would pass the check below for the wrong reason.
        let showingPhoto = "Photo [0-9]+ of [1-9][0-9]*"
        let loaded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value MATCHES %@", showingPhoto),
            object: panel
        )
        guard XCTWaiter().wait(for: [loaded], timeout: 30) == .completed,
              let initialValue = panel.value as? String
        else {
            // A missing value used to count as a pass, which hid a slideshow that never moved.
            XCTFail("PhotosPanel should report which photo it shows, e.g. \"Photo 1 of 5\"")
            return
        }

        // Polls instead of sleeping: done as soon as the photo changes, and two intervals at most.
        let advanced = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value MATCHES %@ AND value != %@", showingPhoto, initialValue),
            object: panel
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [advanced], timeout: 25),
            .completed,
            "Slideshow should have moved on from \"\(initialValue)\" within 25 seconds"
        )
    }
}
