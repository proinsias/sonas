import CoreImage
import Foundation
@testable import Sonas
import Testing

// MARK: - JamLink.parse

@Suite("JamLink")
struct JamLinkTests {
    private static let link = "https://open.spotify.com/socialsession/AbC123xyz"

    @Test(arguments: [
        (link, link),
        ("\(link)?si=0f1e2d3c", "\(link)?si=0f1e2d3c"),
        ("Join my Jam! \(link)", link),
        ("Join my Jam: \(link).", link),
        ("(\(link))", link),
        ("\(link)/", "\(link)/"),
        ("line one\n\(link)\nline three", link),
        ("HTTPS://OPEN.SPOTIFY.COM/socialsession/AbC123xyz", "HTTPS://OPEN.SPOTIFY.COM/socialsession/AbC123xyz")
    ])
    func `accepts a Jam link, bare or inside shared text`(text: String, expected: String) {
        #expect(JamLink.parse(text)?.absoluteString == expected)
    }

    @Test(arguments: [
        "",
        "hello",
        "http://open.spotify.com/socialsession/AbC123xyz",
        "https://open.spotify.com.evil.example/socialsession/AbC123xyz",
        "https://evil.example/open.spotify.com/socialsession/AbC123xyz",
        "https://user@open.spotify.com/socialsession/AbC123xyz",
        "https://:pw@open.spotify.com/socialsession/AbC123xyz",
        "https://open.spotify.com/socialsession/AbC123xyz?si=" + String(repeating: "a", count: 300),
        "https://open.spotify.com:8443/socialsession/AbC123xyz",
        "https://open.spotify.com/track/AbC123xyz",
        "https://open.spotify.com/socialsession/",
        "https://open.spotify.com/socialsession",
        "https://open.spotify.com/socialsession/a/b",
        "https://open.spotify.com/socialsession/a%20b",
        "https://spotify.link/AbC123xyz",
        "sonas://open.spotify.com/socialsession/AbC123xyz"
    ])
    func `rejects anything else`(text: String) {
        #expect(JamLink.parse(text) == nil)
    }

    @Test
    func `takes the first Jam link when the text has several links`() {
        let text = "https://example.com/x \(Self.link) https://open.spotify.com/socialsession/other"
        #expect(JamLink.parse(text)?.absoluteString == Self.link)
    }
}

// MARK: - SharedJamLink expiry

@Suite("SharedJamLink")
struct SharedJamLinkTests {
    private let shared = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private var link: SharedJamLink {
        SharedJamLink(
            url: URL(string: "https://open.spotify.com/socialsession/abc") ?? URL(filePath: "/"),
            sharedAt: shared
        )
    }

    @Test(arguments: [
        (0.0, false),
        (JamLink.lifetime - 1, false),
        (JamLink.lifetime, true),
        (JamLink.lifetime + 1, true),
        (-60.0, false),
        (-24 * 60 * 60.0, true)
    ])
    func `expires after its lifetime`(secondsLater: TimeInterval, expired: Bool) {
        #expect(link.isExpired(at: shared.addingTimeInterval(secondsLater)) == expired)
    }
}

// MARK: - QR code

@Suite("QRCodeView")
struct QRCodeRenderTests {
    @Test
    func `the rendered code decodes to the Jam link`() throws {
        let link = "https://open.spotify.com/socialsession/AbC123xyz?si=0f1e2d3c"
        let image = try #require(QRCodeView.image(for: link))
        let cgImage = try #require(image.cgImage)
        let detector = try #require(CIDetector(
            ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ))

        let features = detector.features(in: CIImage(cgImage: cgImage))
        let messages = features.compactMap { ($0 as? CIQRCodeFeature)?.messageString }

        #expect(messages == [link])
    }
}
