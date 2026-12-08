import CoreImage.CIFilterBuiltins
import SwiftUI

// MARK: - JamPanelView (T074)

struct JamPanelView: View {
    @State var viewModel: JamViewModel

    var body: some View {
        PanelView(title: "Spotify Jam", icon: Icon.jam, tint: AppSection.jam.tint) {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        if !viewModel.isSpotifyInstalled {
            installSpotifyPrompt
        } else if !viewModel.isSpotifyConnected {
            connectSpotifyPrompt
        } else {
            switch viewModel.status {
            case .none, .ended:
                startJamButton
            case .active:
                activeJamView
            case .ending:
                LoadingStateView(rows: 1)
            }
        }

        if let error = viewModel.error {
            Label(error.message, systemImage: Icon.error)
                .font(.footnote)
                .foregroundStyle(Color.errorRed)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, Layout.spacingXS)
        }
    }

    // MARK: - Start button

    private var startJamButton: some View {
        EmptyStateView(
            "Listen Together",
            systemImage: "person.2.wave.2",
            message: "Start a Jam and show a QR code anyone can scan to join."
        ) {
            Button {
                Task { await viewModel.startJam() }
            } label: {
                Label("Start Jam", systemImage: Icon.spotifyPlay)
                    .font(.buttonLabel)
            }
            .sonasProminentButton()
            .disabled(viewModel.isLoading)
            .accessibilityInfo("Start Jam", hint: "Start a Spotify Group Session and show a QR code")
            .accessibilityIdentifier("StartJamButton")
        }
    }

    // MARK: - Active Jam (QR code + end button)

    private var activeJamView: some View {
        VStack(spacing: Layout.spacingL) {
            if let session = viewModel.session, let qrImage = Self.qrCode(for: session.joinURL) {
                Image(platformImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 180, height: 180)
                    // White quiet zone: scanners need light around the code, even in dark mode.
                    .padding(Layout.spacingM)
                    .background(.white, in: RoundedRectangle(cornerRadius: Layout.spacingL, style: .continuous))
                    .accessibilityLabel("Spotify Jam QR code — scan to join")
                    .accessibilityIdentifier("JamQRCode")

                Text("Scan to join the Jam")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryLabel)
            }

            Button {
                Task { await viewModel.endJam() }
            } label: {
                Label("End Jam", systemImage: Icon.spotifyStop)
                    .font(.buttonLabel)
            }
            .sonasSecondaryButton(tint: .errorRed)
            .disabled(viewModel.isLoading)
            .accessibilityInfo("End Jam", hint: "Stop the Spotify Group Session and remove the QR code")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Layout.spacingS)
    }

    // MARK: - Prompts

    private var connectSpotifyPrompt: some View {
        EmptyStateView("Connect Spotify", systemImage: Icon.connect, message: "Sign in to start a Jam.") {
            Button("Connect") {
                Task { await viewModel.connectSpotify() }
            }
            .font(.buttonLabel)
            .sonasProminentButton()
            .accessibilityInfo("Connect Spotify", hint: "Sign in with your Spotify account")
        }
    }

    private var installSpotifyPrompt: some View {
        EmptyStateView("Spotify Not Installed", systemImage: Icon.install, message: "Install Spotify to use Jam.") {
            Button("Get Spotify") {
                if let url = URL(string: "https://apps.apple.com/app/spotify-music-and-podcasts/id324684580") {
                    #if os(macOS)
                        NSWorkspace.shared.open(url)
                    #else
                        UIApplication.shared.open(url)
                    #endif
                }
            }
            .font(.buttonLabel)
            .sonasProminentButton()
            .accessibilityInfo("Get Spotify", hint: "Open App Store to install Spotify")
        }
    }

    // MARK: - QR generation (CoreImage)

    /// Black-on-white QR code for `url`, scaled up without smoothing (draw with `.interpolation(.none)`).
    private static func qrCode(for url: URL) -> PlatformImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let scaledImage = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = CIContext().createCGImage(scaledImage, from: scaledImage.extent) else { return nil }

        #if os(macOS)
            return NSImage(cgImage: cgImage, size: scaledImage.extent.size)
        #else
            return UIImage(cgImage: cgImage)
        #endif
    }
}
