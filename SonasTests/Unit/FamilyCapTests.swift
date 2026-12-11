import Foundation
@testable import Sonas
import Testing

// MARK: - FamilyCapTests

/// A dashboard card shows a few family members and counts the rest.
@MainActor
@Suite("Family card cap")
struct FamilyCapTests {
    private static func members(_ count: Int) -> [FamilyMember] {
        (0 ..< count).map { FamilyMember(id: "m\($0)", displayName: "Member \($0)", location: nil) }
    }

    @Test(arguments: [
        // member count, limit, shown, hidden
        (0, 3, 0, 0), (2, 3, 2, 0), (3, 3, 3, 0), (4, 3, 3, 1), (21, 3, 3, 18)
    ])
    func `the card shows up to the limit and counts the rest`(count: Int, limit: Int, shown: Int, hidden: Int) {
        let result = LocationViewModel.capped(Self.members(count), to: limit)

        #expect(result.shown.count == shown)
        #expect(result.hidden == hidden)
    }

    @Test
    func `the cap keeps the first members in order`() {
        let result = LocationViewModel.capped(Self.members(5), to: 3)

        #expect(result.shown.map(\.id) == ["m0", "m1", "m2"])
    }

    @Test
    func `no limit shows everyone`() {
        let result = LocationViewModel.capped(Self.members(21), to: nil)

        #expect(result.shown.count == 21)
        #expect(result.hidden == 0)
    }
}
