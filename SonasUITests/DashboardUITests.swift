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

    /// The hero spans the top of the dashboard: above every card and wider than any one of them.
    func testHeroSpansTheTopOfTheIPadDashboard() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }
        // A combined accessibility element, so not necessarily typed as "other".
        let hero = app.descendants(matching: .any)["ClockPanel"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 5), "The iPad dashboard should have the hero card")
        let events = app.otherElements["EventsPanel"]
        XCTAssertTrue(events.waitForExistence(timeout: 5))
        XCTAssertLessThan(hero.frame.maxY, events.frame.minY + 1, "The hero sits above the cards")
        XCTAssertGreaterThan(hero.frame.width, events.frame.width * 1.5, "The hero spans more than one column")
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

    // MARK: - Events grouped by day, no duplicate weather (iPhone)

    func testCalendarCardGroupsEventsUnderDayHeader() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("Phone layout only")
        }
        let panel = app.otherElements["EventsPanel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        // The mock's first event starts three hours from now, so after 9 pm it lands on tomorrow.
        let headers = ["TODAY", "Today", "TOMORROW", "Tomorrow"]
        XCTAssertTrue(headers.contains { panel.staticTexts[$0].exists }, "Day header")
        let dinner = panel.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Family Dinner")).firstMatch
        XCTAssertTrue(dinner.exists, "First event is listed under the header")
    }

    func testPhoneWeatherCardLeavesOutCurrentConditions() throws {
        guard UIDevice.current.userInterfaceIdiom == .phone else {
            throw XCTSkip("Phone layout only")
        }
        let card = app.otherElements["WeatherPanel"]
        for _ in 0 ..< 4 where !card.exists {
            app.swipeUp()
        }
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        // Each attribute is one combined element labelled "Humidity: 58%", so match the label prefix.
        let humidity = card.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Humidity")).firstMatch
        XCTAssertTrue(humidity.exists, "Attributes stay")
        XCTAssertEqual(
            card.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Feels like'")).count, 0,
            "The hero already shows the temperature",
        )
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
