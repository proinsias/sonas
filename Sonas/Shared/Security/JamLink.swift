import Foundation

// MARK: - JamLink

/// A Spotify Jam join link, as the Spotify app shares it: `https://open.spotify.com/socialsession/<id>`.
///
/// Spotify has no API to start or join a Jam, so Sonas never creates one. Someone starts a Jam in the
/// Spotify app and shares the link to Sonas, which shows it as a QR code. Only text that is exactly
/// this shape is accepted: the link comes from another app and ends up on a screen the whole room
/// scans, so anything else (another host, a plain `http` link, a path trick) is refused.
///
/// This file is also compiled into the share extension, so it must stay Foundation-only.
enum JamLink {
    private static let host = "open.spotify.com"
    private static let pathPrefix = "socialsession"
    private static let maxIDLength = 128
    /// A real link is about 80 characters; past a few hundred a QR code gets too dense to scan or render.
    private static let maxLength = 300
    private static let surroundingPunctuation =
        CharacterSet(charactersIn: ".,;:!?()<>[]\"'\u{201C}\u{201D}\u{2018}\u{2019}")

    // FIXIT: a fixed 6 hours guesses when the Jam ends; replace it if Spotify offers a way to check.
    /// How long a shared link is shown. A Jam ends when its host ends it, and Sonas can't ask Spotify,
    /// so a link left on the wall would otherwise outlive its Jam.
    static let lifetime: TimeInterval = 6 * 60 * 60

    /// The first Jam link in `text`, which can be the bare link or a message that contains it.
    static func parse(_ text: String) -> URL? {
        for word in text.split(whereSeparator: \.isWhitespace) {
            let candidate = word.trimmingCharacters(in: surroundingPunctuation)
            if let url = jamURL(candidate) { return url }
        }
        return nil
    }

    private static func jamURL(_ candidate: String) -> URL? {
        guard candidate.count <= maxLength,
              let url = URL(string: candidate),
              url.scheme?.lowercased() == "https",
              url.host(percentEncoded: false)?.lowercased() == host,
              url.user(percentEncoded: false) == nil,
              url.password(percentEncoded: false) == nil,
              url.port == nil
        else { return nil }
        let parts = url.path(percentEncoded: true).split(separator: "/").map(String.init)
        guard parts.count == 2, parts[0] == pathPrefix, isValidID(parts[1]) else { return nil }
        return url
    }

    private static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= maxIDLength
            && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}

// MARK: - SharedJamLink

/// A Jam link and when it was shared to Sonas.
struct SharedJamLink: Codable, Equatable {
    let url: URL
    let sharedAt: Date

    /// A link dated well in the future (clock skew, or a bad item from another device) counts as expired,
    /// so it can't stay on a wall display for ever.
    func isExpired(at now: Date) -> Bool {
        let age = now.timeIntervalSince(sharedAt)
        return age >= JamLink.lifetime || age < -Self.clockSkewTolerance
    }

    private static let clockSkewTolerance: TimeInterval = 5 * 60
}

// MARK: - JamLinkStoring

/// Where the shared link lives, so the share extension, the app and the Apple TV all see one value.
@MainActor
protocol JamLinkStoring {
    func load() -> SharedJamLink?
    /// Stores the link; `nil` removes it.
    func save(_ link: SharedJamLink?)
}

// MARK: - KeychainJamLinkStore

/// Keeps the link in the shared keychain (`SharedKeychain`), the same route the Spotify refresh token
/// takes to reach the Apple TV and the share extension. iCloud key-value storage would never sync here:
/// the iCloud capability is off in this project.
struct KeychainJamLinkStore: JamLinkStoring {
    static let service = "sonas.spotify.jamLink"

    func load() -> SharedJamLink? {
        guard let json = SharedKeychain.load(service: Self.service) else { return nil }
        return try? Self.decoder.decode(SharedJamLink.self, from: Data(json.utf8))
    }

    func save(_ link: SharedJamLink?) {
        guard let link else {
            SharedKeychain.save(nil, service: Self.service)
            return
        }
        guard let data = try? Self.encoder.encode(link), let json = String(data: data, encoding: .utf8) else { return }
        SharedKeychain.save(json, service: Self.service)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
