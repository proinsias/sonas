import Foundation

// MARK: - MemberAvatarStyle

/// What a family member's avatar shows: initials and a colour that stays the same for that person.
/// Pure functions, so the rules are testable without a view.
enum MemberAvatarStyle {
    /// First letters of the first and last words ("Mary Jane Watson" gives "MW"); one letter for a
    /// single word; "?" for an empty name.
    static func initials(for name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return "?" }
        guard words.count > 1, let last = words.last?.first else { return String(first).uppercased() }
        return (String(first) + String(last)).uppercased()
    }

    /// An index into the avatar palette, derived from the member ID. FNV-1a over the UTF-8 bytes,
    /// not `hashValue`, which Swift randomises per launch and would recolour everyone each time.
    static func colorIndex(for id: String, count: Int) -> Int {
        guard count > 0 else { return 0 }
        var hash: UInt32 = 0x811C_9DC5
        for byte in id.utf8 {
            hash = (hash ^ UInt32(byte)) &* 0x0100_0193
        }
        return Int(hash % UInt32(count))
    }

    /// The fill for `id`, as "#RRGGBB".
    static func fillHex(for id: String) -> String {
        let fills = Palette.avatarFills
        return fills[colorIndex(for: id, count: fills.count)]
    }
}
