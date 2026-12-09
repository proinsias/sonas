import UIKit
import UniformTypeIdentifiers

// MARK: - ShareViewController

/// Receives a Spotify Jam link shared from the Spotify app and stores it where Sonas (and the Apple TV)
/// can show it as a QR code. It has no screen of its own beyond a one-line confirmation.
final class ShareViewController: UIViewController {
    private let store = KeychainJamLinkStore()

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task { await receiveSharedLink() }
    }

    private func receiveSharedLink() async {
        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        var candidates = items.compactMap { $0.attributedContentText?.string }
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            let types = [UTType.url, UTType.plainText]
            for type in types where provider.hasItemConformingToTypeIdentifier(type.identifier) {
                let item = try? await provider.loadItem(forTypeIdentifier: type.identifier)
                if let url = item as? URL {
                    candidates.append(url.absoluteString)
                } else if let text = item as? String {
                    candidates.append(text)
                }
            }
        }

        if let url = candidates.lazy.compactMap({ JamLink.parse($0) }).first {
            store.save(SharedJamLink(url: url, sharedAt: Date()))
            finish(message: "Jam link shared with Sonas.")
        } else {
            finish(message: "That isn't a Spotify Jam link. In Spotify, start a Jam and share its link.")
        }
    }

    /// Always ends the request, so the share sheet never hangs.
    private func finish(message: String) {
        let alert = UIAlertController(title: "Sonas", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        present(alert, animated: true)
    }
}
