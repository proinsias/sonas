import SwiftUI

// MARK: - JamLinkSection

/// The shared Jam link as a QR code, or how to share one. iPhone, iPad and Mac; Apple TV shows the
/// code in its own tile and detail view.
struct JamLinkSection: View {
    let viewModel: NowPlayingViewModel

    @Environment(\.panelDensity) private var density

    var body: some View {
        VStack(spacing: Layout.spacingS) {
            if let url = viewModel.jamLink {
                QRCodeView(
                    url: url,
                    side: density == .expanded ? 220 : 160,
                    accessibilityText: "Spotify Jam QR code. Scan to join."
                )
                .accessibilityIdentifier("JamQRCode")
                Label {
                    Text("Scan to join the Jam")
                } icon: {
                    Image(systemName: Icon.spotifyQR)
                        .symbolBounceOnAppear()
                }
                .font(.rowDetail)
                .foregroundStyle(Color.secondaryLabel)
                Button("Clear", role: .destructive) { viewModel.clearJamLink() }
                    .sonasSecondaryButton(tint: .errorRed)
                    .accessibilityInfo("Clear Jam link", hint: "Remove the Jam QR code")
                    .accessibilityIdentifier("ClearJamLinkButton")
            } else {
                Text("Start a Jam in Spotify, then share it to Sonas or paste its link here.")
                    .font(.rowDetail)
                    .foregroundStyle(Color.secondaryLabel)
                    .multilineTextAlignment(.center)
                PasteButton(payloadType: String.self) { strings in
                    // The pasteboard closure isn't main-actor isolated.
                    let text = strings.joined(separator: " ")
                    Task { @MainActor in viewModel.shareJamLink(from: text) }
                }
                .accessibilityIdentifier("PasteJamLinkButton")
            }
            if let message = viewModel.jamLinkMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Color.errorRed)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
