import SwiftUI

struct MacSonasCommands: Commands {
    var body: some Commands {
        // The app has one dashboard window, so there is no New Window.
        CommandGroup(replacing: .newItem) {}

        // The sections and Refresh join the system View menu rather than adding a second one.
        CommandGroup(before: .sidebar) {
            ForEach(AppSection.allCases.filter { $0 != .settings }) { section in
                Button(section.title) {
                    NotificationCenter.default.post(name: .sonasNavigationRequested, object: section)
                }
                .keyboardShortcut(section.keyboardShortcut)
            }

            Divider()

            Button("Refresh All") {
                NotificationCenter.default.post(name: .sonasRefreshRequested, object: nil)
            }
            .keyboardShortcut(SonasCommands.refreshAllShortcut)

            Divider()
        }
    }
}
