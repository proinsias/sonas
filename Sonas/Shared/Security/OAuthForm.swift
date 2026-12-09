import Foundation

// MARK: - OAuthForm

/// Encodes OAuth token-endpoint requests (Google and Spotify both take form posts).
enum OAuthForm {
    /// `application/x-www-form-urlencoded` body with every value percent-encoded.
    static func body(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let pairs = fields.keys.sorted().map { key -> String in
            let value = fields[key]?.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            return "\(key)=\(value)"
        }
        return Data(pairs.joined(separator: "&").utf8)
    }
}
