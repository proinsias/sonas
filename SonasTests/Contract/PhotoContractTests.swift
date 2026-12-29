import Foundation
@testable import Sonas
import Testing

// MARK: - PhotoContractTests (T064)

/// How the photo panel reacts to what `PhotoServiceProtocol` reports: an empty album is an empty panel, not an
/// error, and a refused permission shows the permission error.
@MainActor
@Suite("Photo Service Contract Tests")
struct PhotoContractTests {
    /// Fails every fetch with `failure`.
    private final class FailingPhotoService: PhotoServiceProtocol, @unchecked Sendable {
        let selectedAlbumName: String? = "Family Album"
        let failure: PhotoServiceError

        init(failure: PhotoServiceError) {
            self.failure = failure
        }

        func fetchRecentPhotos(limit _: Int) async throws -> [Photo] {
            throw failure
        }

        func loadThumbnail(for _: Photo, size _: CGSize) async throws -> Data {
            Data()
        }

        func loadFullImage(for _: Photo) async throws -> Data {
            Data()
        }
    }

    @Test
    func `given the service lists photos when the panel loads then it shows them in that order`() async {
        let vm = PhotoViewModel(service: PhotoServiceMock())

        await vm.load()

        #expect(vm.photos == PhotoServiceMock.fixtures)
        #expect(vm.error == nil)
        #expect(vm.isLoading == false)
    }

    @Test
    func `given an album with no photos when the panel loads then it is empty without an error`() async {
        let vm = PhotoViewModel(service: FailingPhotoService(failure: .albumEmpty))

        await vm.load()

        #expect(vm.photos.isEmpty)
        #expect(vm.error == nil)
        #expect(vm.isLoading == false)
    }

    @Test
    func `given photo access is refused when the panel loads then it shows the permission error`() async {
        let vm = PhotoViewModel(service: FailingPhotoService(failure: .permissionDenied))

        await vm.load()

        #expect(vm.error == .permissionDenied)
    }

    @Test
    func `given the album is gone when the panel loads then it shows a retryable error`() async {
        let vm = PhotoViewModel(service: FailingPhotoService(failure: .albumNotFound))

        await vm.load()

        #expect(vm.error?.isRetryable == true)
    }
}
