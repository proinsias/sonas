import XCTest

/// The Now Playing panel's Connect flow, with the mock Spotify account signed out. The mock skips
/// Spotify's web sign-in sheet, so this checks the wiring: the button, the state change and the
/// first fetch.
@MainActor
final class NowPlayingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment = [
            "USE_MOCK_LOCATION": "1",
            "USE_MOCK_WEATHER": "1",
            "USE_MOCK_CALENDAR": "1",
            "USE_MOCK_TASKS": "1",
            "USE_MOCK_PHOTOS": "1",
            "USE_MOCK_JAM": "disconnected"
        ]
        app.launch()
    }

    func testConnectingSpotifyShowsTheCurrentTrack() {
        let panel = app.otherElements["NowPlayingPanel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let connect = panel.buttons["Connect Spotify"]
        XCTAssertTrue(connect.waitForExistence(timeout: 3), "A signed-out panel should offer Connect Spotify")
        for _ in 0 ..< 6 where !connect.isHittable {
            app.swipeUp()
        }

        connect.tap()

        let track = panel.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Family Playlist")).firstMatch
        XCTAssertTrue(track.waitForExistence(timeout: 3), "The track should replace the Connect prompt")
        XCTAssertFalse(connect.exists)
    }
}
