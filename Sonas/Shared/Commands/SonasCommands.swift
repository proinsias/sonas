import SwiftUI

#if !os(tvOS) && !os(watchOS)

    // MARK: - SonasSceneCommands

    /// What the keyboard commands do in one window. Each window's root view publishes its own with
    /// `focusedSceneValue`, so a command acts on the focused window only. The iPad can show several Sonas
    /// windows side by side, and a broadcast notification used to switch, open Settings in and refresh all of
    /// them at once.
    struct SonasSceneCommands {
        /// Shows `section` in this window.
        let navigate: @MainActor (AppSection) -> Void
        /// Opens Settings the way this window's layout does.
        let openSettings: @MainActor () -> Void
        /// Refreshes every panel in this window.
        let refreshAll: @MainActor () -> Void
    }

    private struct SonasSceneCommandsKey: FocusedValueKey {
        typealias Value = SonasSceneCommands
    }

    extension FocusedValues {
        /// The focused window's commands (see `SonasSceneCommands`).
        var sonasSceneCommands: SonasSceneCommands? {
            get { self[SonasSceneCommandsKey.self] }
            set { self[SonasSceneCommandsKey.self] = newValue }
        }
    }

    // MARK: - SonasCommands

    /// Registers all Sonas keyboard shortcuts with the SwiftUI command system.
    /// This provides the Command-key overlay on iPadOS (FR-004). Each command acts on the focused window only.
    struct SonasCommands: Commands {
        /// Command-R for Refresh All. Lowercase: a capital letter brings in Shift, which made it Shift-Command-R.
        @MainActor static let refreshAllShortcut = KeyboardShortcut("r", modifiers: .command)

        @FocusedValue(\.sonasSceneCommands) private var scene

        var body: some Commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings...") {
                    scene?.openSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(scene == nil)
            }

            CommandMenu("Navigate") {
                ForEach(AppSection.allCases.filter { $0 != .settings }) { section in
                    Button(section.title) {
                        scene?.navigate(section)
                    }
                    .keyboardShortcut(section.keyboardShortcut)
                    .disabled(scene == nil)
                }
            }

            CommandGroup(after: .pasteboard) {
                Button("Refresh All") {
                    scene?.refreshAll()
                }
                .keyboardShortcut(Self.refreshAllShortcut)
                .disabled(scene == nil)
            }
        }
    }
#endif
