import Foundation
@testable import Sonas
import Testing

// MARK: - LocationRemotePushTests

@MainActor
@Suite("Family push in the background")
struct LocationRemotePushTests {
    @Test
    func `given a push that is not from CloudKit when it is handled then nothing is fetched`() async {
        let result = await FamilyRemoteChanges.handleFetching(
            ["aps": ["content-available": 1]], store: InMemoryFamilyRecordStore(), cache: CacheService(container: nil)
        )

        #expect(result == .notFamily)
    }
}
