import XCTest

/// The Now Playing panel: the Connect flow with the mock Spotify account signed out (the mock skips
/// Spotify's web sign-in sheet, so this checks the wiring: the button, the state change and the
/// first fetch), and the QR code for a shared Jam link.
@MainActor
final class NowPlayingUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(mockJam: String) {
        app = XCUIApplication()
        app.launchEnvironment = [
            "USE_MOCK_LOCATION": "1",
            "USE_MOCK_WEATHER": "1",
            "USE_MOCK_CALENDAR": "1",
            "USE_MOCK_TASKS": "1",
            "USE_MOCK_PHOTOS": "1",
            "USE_MOCK_JAM": mockJam
        ]
        app.launch()
    }

    func testConnectingSpotifyShowsTheCurrentTrack() {
        launch(mockJam: "disconnected")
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

    /// SC-005: a Jam link shared to Sonas appears as a QR code, and Clear removes it.
    func testSharedJamLinkShowsAQRCodeUntilCleared() {
        launch(mockJam: "jam")
        let panel = app.otherElements["NowPlayingPanel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let qrCode = panel.images["JamQRCode"]
        let clear = panel.buttons["ClearJamLinkButton"]
        for _ in 0 ..< 6 where !clear.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(qrCode.exists, "A shared Jam link should show its QR code")

        clear.tap()

        XCTAssertTrue(panel.buttons["PasteJamLinkButton"].waitForExistence(timeout: 3), "Clearing should offer Paste")
        XCTAssertFalse(qrCode.exists)
    }
}
