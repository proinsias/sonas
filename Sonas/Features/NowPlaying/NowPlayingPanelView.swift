import AuthenticationServices
import SwiftUI

// MARK: - NowPlayingPanelView

/// What the family's Spotify account is playing (iPhone, iPad and Mac; Apple TV has its own tile).
struct NowPlayingPanelView: View {
    let viewModel: NowPlayingViewModel

    @Environment(\.panelDensity) private var density

    var body: some View {
        PanelView(title: AppSection.nowPlaying.title, icon: Icon.music, tint: AppSection.nowPlaying.tint) {
            VStack(spacing: Layout.spacingM) {
                content
                Divider()
                // Beside the Spotify states, not inside them: a Jam link needs no Spotify sign-in.
                JamLinkSection(viewModel: viewModel)
            }
        }
        // Cancelled when the panel leaves the screen, so revisiting never stacks a second loop.
        .task { await viewModel.run() }
    }

    @ViewBuilder
    private var content: some View {
        if !viewModel.isConfigured {
            EmptyStateView(
                "Spotify Not Set Up",
                systemImage: Icon.music,
                message: "Enter a Spotify client ID in Settings to see what's playing."
            ) {
                OpenSettingsButton()
            }
        } else if !viewModel.isConnected {
            EmptyStateView("Connect Spotify", systemImage: Icon.connect, message: "See what's playing on Spotify.") {
                SpotifyConnectButton(viewModel: viewModel)
                    .sonasProminentButton()
            }
        } else if viewModel.isLoading {
            skeleton
        } else if let track = viewModel.track {
            // The track is kept through a failed refresh so a wall display doesn't flicker; after repeated
            // failures it would otherwise keep saying "Now playing" with no sign it is out of date.
            trackRow(track)
                .staleDataBadge(isStale: viewModel.error != nil, lastUpdated: viewModel.lastUpdated) {
                    Task { await viewModel.refresh() }
                }
        } else if let error = viewModel.error {
            EmptyStateView(error.title, systemImage: Icon.error, message: error.message, symbolTint: .errorRed) {
                // Not retryable means Spotify revoked access: the fix is to connect again.
                if !error.isRetryable {
                    SpotifyConnectButton(viewModel: viewModel)
                        .sonasProminentButton()
                }
            }
        } else {
            EmptyStateView("Nothing Playing", systemImage: Icon.music)
        }
    }

    /// The loading state is the real row, built from a stand-in track, so nothing shifts when data arrives.
    private var skeleton: some View {
        trackRow(.placeholder(now: .now))
            .skeleton(panelName: "Now Playing")
    }

    private var artworkSize: CGFloat {
        density == .expanded ? 120 : 64
    }

    private func trackRow(_ track: NowPlayingTrack) -> some View {
        HStack(spacing: Layout.spacingM) {
            artwork(track.albumArtURL)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.rowTitle.weight(.semibold))
                    .foregroundStyle(Color.panelForeground)
                    .lineLimit(2)
                Text(track.artistName)
                    .font(.rowDetail)
                    .foregroundStyle(Color.secondaryLabel)
                    .lineLimit(1)
                if !track.isPlaying {
                    Text("Paused")
                        .font(.rowDetail)
                        .foregroundStyle(Color.secondaryLabel)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(track.isPlaying ? "Now playing" : "Paused"): \(track.title) by \(track.artistName)"
        )
    }

    private func artwork(_ url: URL?) -> some View {
        Group {
            if let url {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.divider
                }
            } else {
                ZStack {
                    Color.divider
                    Image(systemName: Icon.music).foregroundStyle(AppSection.nowPlaying.tint)
                }
            }
        }
        .frame(width: artworkSize, height: artworkSize)
        .clipShape(RoundedRectangle(cornerRadius: Layout.spacingS, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - SpotifyConnectButton

/// Opens Spotify's sign-in page in a system web sheet. Shared by the panel and Settings; style it
/// at the call site.
struct SpotifyConnectButton: View {
    let viewModel: NowPlayingViewModel

    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    var body: some View {
        Button("Connect Spotify") {
            let session = webAuthenticationSession
            Task {
                await viewModel.connect { url, scheme in
                    do {
                        return try await session.authenticate(using: url, callbackURLScheme: scheme)
                    } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                        throw CancellationError()
                    }
                }
            }
        }
        .disabled(viewModel.isConnecting)
        .accessibilityInfo("Connect Spotify", hint: "Sign in with your Spotify account")
    }
}
