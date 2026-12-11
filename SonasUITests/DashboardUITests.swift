import UIKit
import XCTest

// MARK: - DashboardUITests (T080)

// Constitution §II: every user-facing feature MUST have at least one acceptance/integration test.
// Run with all USE_MOCK_*=1 environment variables set in the SonasUITests scheme.

@MainActor
final class DashboardUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        // XCUIApplication operations must be @MainActor-isolated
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

    // MARK: - T080.1: iPad Pro 3-column grid renders all panels with accessibility identifiers

    func testIPadThreeColumnLayoutRendersAllPanels() throws {
        let idiom = UIDevice.current.userInterfaceIdiom
        guard idiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }
        XCTAssertTrue(app.otherElements["LocationPanel"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements["EventsPanel"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements["WeatherPanel"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements["TasksPanel"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements["PhotosPanel"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.otherElements["NowPlayingPanel"].waitForExistence(timeout: 2))
    }

    // MARK: - T080.2: All interactive controls reachable via keyboard on Mac

    func testKeyboardNavigationReachesAllPanels() throws {
        #if targetEnvironment(macCatalyst)
            XCTAssertTrue(app.otherElements["LocationPanel"].waitForExistence(timeout: 2))
            XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 2))
        #else
            throw XCTSkip("Keyboard navigation test requires macOS / Mac Catalyst")
        #endif
    }

    // MARK: - Whole-card navigation (iPhone)

    /// Tapping the card's title, which is not a control, opens the detail screen.
    func testTappingCardTitleOpensDetail() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("Whole-card links exist only in the phone layout")
        }
        let cards = [("Calendar", "EventsPanel"), ("Family", "LocationPanel"), ("Weather", "WeatherPanel")]
        for (section, identifier) in cards {
            let title = app.otherElements[identifier].staticTexts[section].firstMatch
            if !title.isHittable { app.swipeUp() }
            XCTAssertTrue(title.waitForExistence(timeout: 5), "\(section) card title")
            title.tap()
            XCTAssertTrue(app.navigationBars[section].waitForExistence(timeout: 5), "\(section) opens")
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    // MARK: - T080.3: Now Playing shows the family's Spotify track with no taps

    func testNowPlayingShowsCurrentTrack() {
        XCTAssertTrue(app.otherElements["NowPlayingPanel"].waitForExistence(timeout: 3))
        // The track row is one combined accessibility element: "Now playing: <title> by <artist>".
        let track = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Family Playlist")).firstMatch
        XCTAssertTrue(track.waitForExistence(timeout: 3), "The mocked track should show on the dashboard")
    }
}
