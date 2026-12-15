import SwiftUI

// MARK: - openSonasSettings

/// A comparable wrapper around the "open Settings" closure. A bare closure cannot be compared, so SwiftUI
/// would treat every update as a change and re-evaluate each view that reads it.
struct OpenSettingsAction: Equatable {
    /// Changes whenever the closure would behave differently, for example when the root layout changes.
    let id: AnyHashable
    let perform: @MainActor () -> Void

    init(id: some Hashable, perform: @escaping @MainActor () -> Void) {
        self.id = AnyHashable(id)
        self.perform = perform
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}

extension EnvironmentValues {
    /// Opens Sonas's own Settings screen: the sheet on iPhone, the Settings section on iPad and Mac.
    /// Nil where there is no such screen (Apple TV), so `OpenSettingsButton` hides itself there.
    @Entry var openSonasSettings: OpenSettingsAction?
}

// MARK: - OpenSettingsButton

/// The action for empty states that tell the user to change something in Settings.
struct OpenSettingsButton: View {
    @Environment(\.openSonasSettings) private var openSettings

    var body: some View {
        if let openSettings {
            Button(action: openSettings.perform) {
                Label("Open Settings", systemImage: Icon.settings)
                    .font(.buttonLabel)
            }
            .sonasProminentButton()
            .accessibilityInfo("Open Settings", hint: "Go to Sonas settings")
        }
    }
}
