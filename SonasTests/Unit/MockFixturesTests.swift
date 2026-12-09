@testable import Sonas
import Testing

// MARK: - MockFixturesTests

/// `MOCK_LONG_LISTS=1` makes the mocks return more rows than fit on screen, for checking how
/// lists scroll. Without it the mocks must return exactly their usual fixtures.
@Suite("Mock long lists")
struct MockFixturesTests {
    @Test
    func `without the flag no extra rows are added`() {
        #expect(MockFixtures.longList(environment: [:]) { $0 }.isEmpty)
    }

    @Test(arguments: ["0", "true", ""])
    func `only the value 1 turns long lists on`(value: String) {
        #expect(MockFixtures.longList(environment: ["MOCK_LONG_LISTS": value]) { $0 }.isEmpty)
    }

    @Test
    func `with the flag eighteen rows are added in order`() {
        let rows = MockFixtures.longList(environment: ["MOCK_LONG_LISTS": "1"]) { $0 }
        #expect(rows == Array(0 ..< 18))
    }
}
