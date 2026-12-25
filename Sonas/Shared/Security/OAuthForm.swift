import Foundation

// MARK: - OAuthForm

/// Encodes OAuth token-endpoint requests (Google and Spotify both take form posts).
enum OAuthForm {
    /// RFC 3986 unreserved characters, ASCII only. `CharacterSet.alphanumerics` would also let through
    /// non-ASCII letters and digits (`é`, `٣`), which then reach the server unencoded.
    static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    /// `application/x-www-form-urlencoded` body with every value percent-encoded.
    static func body(_ fields: [String: String]) -> Data {
        let pairs = fields.keys.sorted().map { key -> String in
            let value = fields[key]?.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
            return "\(key)=\(value)"
        }
        return Data(pairs.joined(separator: "&").utf8)
    }
}
