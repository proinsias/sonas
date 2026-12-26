@testable import Sonas
import SwiftUI
import Testing

@MainActor
@Suite("AppSection Unit Tests")
struct AppSectionTests {
    @Test
    func `all app section cases have valid metadata`() {
        for section in AppSection.allCases {
            #expect(!section.id.isEmpty)
            #expect(!section.title.isEmpty)
            #expect(!section.systemImage.isEmpty)
            #expect(section.keyboardShortcut != nil)
        }
    }

    /// The UI test can only press the keys; this pins what the menu item is bound to.
    @Test
    func `refresh all is bound to plain command r without shift`() {
        #expect(SonasCommands.refreshAllShortcut.key == "r")
        #expect(SonasCommands.refreshAllShortcut.modifiers == .command)
    }

    @Test
    func `app section default is dashboard`() {
        #expect(AppSection.dashboard.id == "dashboard")
    }

    @Test
    func `app section shortcut mapping is correct`() {
        #expect(AppSection.dashboard.keyboardShortcut?.key == "1")
        #expect(AppSection.location.keyboardShortcut?.key == "2")
        #expect(AppSection.calendar.keyboardShortcut?.key == "3")
        #expect(AppSection.weather.keyboardShortcut?.key == "4")
        #expect(AppSection.tasks.keyboardShortcut?.key == "5")
        #expect(AppSection.photos.keyboardShortcut?.key == "6")
        #expect(AppSection.nowPlaying.keyboardShortcut?.key == "7")
        #expect(AppSection.settings.keyboardShortcut?.key == ",")
    }

    @Test
    func `app section titles are unique`() {
        let titles = AppSection.allCases.map(\.title)
        #expect(Set(titles).count == titles.count)
    }
}
