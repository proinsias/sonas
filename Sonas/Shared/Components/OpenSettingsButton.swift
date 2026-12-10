import SwiftUI

// MARK: - openSonasSettings

extension EnvironmentValues {
    /// Opens Sonas's own Settings screen: the sheet on iPhone, the Settings section on iPad and Mac.
    /// Nil where there is no such screen (Apple TV), so `OpenSettingsButton` hides itself there.
    @Entry var openSonasSettings: (@MainActor () -> Void)?
}

// MARK: - OpenSettingsButton

/// The action for empty states that tell the user to change something in Settings.
struct OpenSettingsButton: View {
    @Environment(\.openSonasSettings) private var openSettings

    var body: some View {
        if let openSettings {
            Button(action: openSettings) {
                Label("Open Settings", systemImage: Icon.settings)
                    .font(.buttonLabel)
            }
            .sonasProminentButton()
            .accessibilityInfo("Open Settings", hint: "Go to Sonas settings")
        }
    }
}
