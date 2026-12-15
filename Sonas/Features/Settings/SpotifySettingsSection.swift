import SwiftUI

// MARK: - SpotifySettingsSection

/// Settings rows for Spotify: the client ID, then connect or disconnect.
struct SpotifySettingsSection: View {
    var nowPlayingVM: NowPlayingViewModel
    @State private var savedClientID = SpotifyClientIDStore.clientID

    var body: some View {
        section
    }

    private var section: some View {
        // Reading this ties the section to a save: the view model's `isConfigured` reads the keychain,
        // which SwiftUI cannot observe.
        _ = savedClientID
        return Section {
            if nowPlayingVM.isConnected {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.successGreen)
                        .accessibilityHidden(true)
                    Text("Connected")
                    Spacer()
                    Button("Disconnect") {
                        Task { await nowPlayingVM.disconnect() }
                    }
                    .foregroundStyle(Color.errorRed)
                    .accessibilityInfo("Disconnect Spotify", hint: "Sign out of Spotify on every device")
                }
            } else {
                if nowPlayingVM.isConfigured {
                    SpotifyConnectButton(viewModel: nowPlayingVM)
                        .foregroundStyle(Color.accent)
                } else {
                    HStack {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(Color.secondaryLabel)
                            .accessibilityHidden(true)
                        Text("Not set up: enter a Spotify client ID")
                            .foregroundStyle(Color.secondaryLabel)
                    }
                }
                SpotifyClientIDField(savedClientID: $savedClientID)
                    .onChange(of: savedClientID) { _, _ in
                        // The Now Playing panel reads whether Spotify is set up from the view model.
                        Task { await nowPlayingVM.refresh() }
                    }
            }
        } header: {
            Text("Spotify")
        } footer: {
            if !nowPlayingVM.isConnected {
                Text(
                    "From developer.spotify.com/dashboard. Add \(SpotifyConfig.redirectURI) as a redirect URI "
                        + "for it. Saved for all your devices."
                )
            }
        }
    }
}
