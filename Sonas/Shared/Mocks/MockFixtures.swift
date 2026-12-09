import Foundation

// MARK: - MockFixtures

/// Lets the mock services return long lists, for checking how screens cope with more rows than
/// fit (Family members, Apple TV calendar events). Set `MOCK_LONG_LISTS=1` alongside the
/// `USE_MOCK_*` flags; without it the mocks return their usual fixtures.
enum MockFixtures {
    static let longListKey = "MOCK_LONG_LISTS"

    /// More than the fifteen rows the Step 0 tvOS scroll check asks for.
    private static let longListCount = 18

    /// Extra rows to append to a mock's fixtures: `make(0) ... make(17)` when long lists are on,
    /// none otherwise.
    static func longList<Row>(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        _ make: (Int) -> Row
    ) -> [Row] {
        guard environment[longListKey] == "1" else { return [] }
        return (0 ..< longListCount).map(make)
    }
}
