@testable import Sonas
import Testing

@Suite("MemberAvatarStyle")
struct MemberAvatarStyleTests {
    @Test(arguments: [
        ("Alice", "A"),
        ("alice smith", "AS"),
        ("Mary Jane Watson", "MW"),
        ("  Bob   ", "B"),
        ("Émile Zola", "ÉZ"),
        ("", "?"),
        ("   ", "?")
    ])
    func `initials come from the first and last word`(name: String, expected: String) {
        #expect(MemberAvatarStyle.initials(for: name) == expected)
    }

    /// The expected indexes are FNV-1a values worked out by hand, so a change to the hash (or a
    /// switch to `hashValue`, which differs per launch) fails here.
    @Test(arguments: [
        ("member-abc", 6),
        ("alice", 7),
        ("bob", 4),
        ("carol", 2)
    ])
    func `colour index is stable for a given id`(id: String, expected: Int) {
        #expect(MemberAvatarStyle.colorIndex(for: id, count: 8) == expected)
    }

    @Test
    func `colour index stays inside the palette`() {
        for id in ["", "x", "member-_zzz", "🙂"] {
            let index = MemberAvatarStyle.colorIndex(for: id, count: Palette.avatarFills.count)
            #expect((0 ..< Palette.avatarFills.count).contains(index))
        }
    }

    @Test
    func `an empty palette gives index zero`() {
        #expect(MemberAvatarStyle.colorIndex(for: "alice", count: 0) == 0)
    }
}
