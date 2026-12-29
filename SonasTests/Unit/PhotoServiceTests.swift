import Foundation
import Photos
@testable import Sonas
import Testing

// MARK: - PhotoServiceTests (T067)

/// What PhotoService asks Photos for. The fetch itself needs a photo library, but its options do not.
@MainActor
@Suite("Photo Service Unit Tests")
struct PhotoServiceTests {
    @Test
    func `given an album when its recent photos are fetched then the newest come first`() {
        let options = PhotoService.recentPhotosOptions(limit: 20)

        #expect(options.sortDescriptors?.count == 1)
        #expect(options.sortDescriptors?.first?.key == "creationDate")
        #expect(options.sortDescriptors?.first?.ascending == false)
    }

    @Test(arguments: [3, 20])
    func `given a limit when recent photos are fetched then Photos is asked for at most that many`(limit: Int) {
        #expect(PhotoService.recentPhotosOptions(limit: limit).fetchLimit == limit)
    }
}
