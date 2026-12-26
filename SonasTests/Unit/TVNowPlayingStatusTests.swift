import Foundation
@testable import Sonas
import Testing

// MARK: - TVNowPlayingStatusTests

/// What the Apple TV's Now Playing tile says with no track. A revoked Spotify grant leaves the account
/// "connected" (the refresh token is still stored) with no track, which used to read as "Nothing playing".
@MainActor
@Suite("Apple TV Now Playing status")
struct TVNowPlayingStatusTests {
    private static let revoked = PanelError(title: "Spotify Disconnected", message: "", isRetryable: false)
    private static let transient = PanelError(title: "Couldn't Load", message: "", isRetryable: true)

    @Test
    func `given spotify is not connected when nothing plays then the tile asks to connect on the iphone`() {
        let text = TVNowPlayingPanel.statusText(isConnected: false, error: nil)
        #expect(text == "Connect Spotify in Sonas on your iPhone")
    }

    @Test
    func `given spotify is connected and quiet when nothing plays then the tile says nothing is playing`() {
        #expect(TVNowPlayingPanel.statusText(isConnected: true, error: nil) == "Nothing playing")
    }

    @Test
    func `given a revoked grant when the tile has no track then it asks to reconnect on the iphone`() {
        let text = TVNowPlayingPanel.statusText(isConnected: true, error: Self.revoked)
        #expect(text == "Reconnect Spotify in Sonas on your iPhone")
    }

    @Test
    func `given a failed refresh when the tile has no track then it names the failure`() {
        #expect(TVNowPlayingPanel.statusText(isConnected: true, error: Self.transient) == "Couldn't Load")
    }
}
