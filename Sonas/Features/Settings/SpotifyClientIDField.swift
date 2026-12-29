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
        SpotifyClientIDField.isWellFormed(trimmed) && SpotifyConfig(clientID: trimmed) != nil
            && trimmed != savedClientID
    }

    /// Spotify client IDs are 32 hexadecimal characters. Anything else (a partial paste, or one with its
    /// "Client ID" label) was saved for every device and opened a sign-in page that failed with INVALID_CLIENT.
    static func isWellFormed(_ clientID: String) -> Bool {
        clientID.count == 32 && clientID.allSatisfy(\.isHexDigit)
    }

    /// Why Save is unavailable for what was typed, when it isn't simply empty or unchanged.
    private var problem: String? {
        guard !trimmed.isEmpty, trimmed != savedClientID, !SpotifyClientIDField.isWellFormed(trimmed) else {
            return nil
        }
        return "A Spotify client ID is 32 letters and digits, 0 to 9 and a to f."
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
            if let problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(Color.secondaryLabel)
            }
            Button("Save Client ID") {
                SpotifyClientIDStore.save(clientID: trimmed)
                savedClientID = trimmed
            }
            .foregroundStyle(Color.accent)
            .disabled(!canSave)
            .accessibilityInfo("Save Spotify client ID", hint: "Stores it for all your devices")
        }
        // The owner loads the saved ID when it appears, which may be after this field appears.
        .onChange(of: savedClientID, initial: true) { _, saved in
            if input.isEmpty { input = saved ?? "" }
        }
    }
}
