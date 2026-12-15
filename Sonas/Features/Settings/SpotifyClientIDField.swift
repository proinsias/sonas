import SwiftUI

// MARK: - SpotifyClientIDField

/// Where the Spotify client ID is entered. It is saved to the shared keychain, so the other devices on this
/// Apple ID pick it up without their own setup.
struct SpotifyClientIDField: View {
    /// The ID saved so far. The owner reads it again after a save, so views that depend on whether
    /// Spotify is set up refresh.
    @Binding var savedClientID: String?
    @State private var input = ""

    private var trimmed: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        SpotifyConfig(clientID: trimmed) != nil && trimmed != savedClientID
    }

    var body: some View {
        Group {
            TextField("Spotify client ID", text: $input, prompt: Text("Paste your client ID"))
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
            #if !os(macOS)
                .textInputAutocapitalization(.never)
            #endif
                .accessibilityIdentifier("SpotifyClientIDField")
            Button("Save Client ID") {
                SpotifyClientIDStore.save(clientID: trimmed)
                savedClientID = trimmed
            }
            .foregroundStyle(Color.accent)
            .disabled(!canSave)
            .accessibilityInfo("Save Spotify client ID", hint: "Stores it for all your devices")
        }
        .onAppear { input = savedClientID ?? "" }
    }
}
