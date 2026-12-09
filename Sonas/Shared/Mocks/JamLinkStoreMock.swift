import Foundation

// MARK: - InMemoryJamLinkStore

/// A Jam link store that never touches the keychain, for mock runs and tests.
@MainActor
final class InMemoryJamLinkStore: JamLinkStoring {
    private var link: SharedJamLink?

    init(link: SharedJamLink? = nil) {
        self.link = link
    }

    func load() -> SharedJamLink? {
        link
    }

    func save(_ link: SharedJamLink?) {
        self.link = link
    }

    /// A link shared just now, for the mock run that shows the QR code.
    static func withFixtureLink(now: Date = Date()) -> InMemoryJamLinkStore {
        let url = URL(string: "https://open.spotify.com/socialsession/MockJamSession1") ?? URL(filePath: "/")
        return InMemoryJamLinkStore(link: SharedJamLink(url: url, sharedAt: now))
    }
}
