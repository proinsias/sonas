import Foundation
@testable import Sonas
import Testing

// MARK: - LocationRemotePushTests

@MainActor
@Suite("Family push in the background")
struct LocationRemotePushTests {
    @Test
    func `given a push that is not from CloudKit when it is handled then nothing is fetched`() async {
        let store = InMemoryFamilyRecordStore()

        let result = await FamilyRemoteChanges.handleFetching(
            ["aps": ["content-available": 1]], store: store, cache: CacheService(container: nil)
        )

        #expect(result == nil)
        #expect(await store.publishCount == 0)
    }
}
