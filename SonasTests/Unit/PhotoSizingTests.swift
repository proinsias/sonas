import Foundation
@testable import Sonas
import Testing

// MARK: - PhotoSizingTests

/// Photos are requested at the size they are drawn at on the screen, not at a fixed 400 x 400.
@MainActor
@Suite("Photo request size")
struct PhotoSizingTests {
    private final class SpyPhotoService: PhotoServiceProtocol, @unchecked Sendable {
        let selectedAlbumName: String? = "Album"
        private(set) var requestedSizes: [CGSize] = []

        func fetchRecentPhotos(limit _: Int) async throws -> [Photo] {
            PhotoServiceMock.fixtures
        }

        func loadThumbnail(for _: Photo, size: CGSize) async throws -> Data {
            requestedSizes.append(size)
            return Data()
        }

        func loadFullImage(for _: Photo) async throws -> Data {
            Data()
        }

        func selectSharedAlbum() async throws -> String {
            "Album"
        }
    }

    @Test(arguments: [
        // view in points, scale, expected pixels
        (CGSize(width: 200, height: 200), 3.0, CGSize(width: 600, height: 600)),
        (CGSize(width: 390, height: 200), 3.0, CGSize(width: 1200, height: 600)),
        (CGSize(width: 333, height: 200), 2.0, CGSize(width: 700, height: 400)),
        (CGSize(width: 1366, height: 1024), 2.0, CGSize(width: 2800, height: 2100)),
        (CGSize(width: 3000, height: 3000), 3.0, CGSize(width: 4096, height: 4096)),
        (CGSize.zero, 3.0, CGSize.zero)
    ])
    func `the request is the view size times the scale, rounded up and capped`(
        view: CGSize, scale: CGFloat, expected: CGSize
    ) {
        #expect(PhotoViewModel.pixelSize(for: view, scale: scale) == expected)
    }

    @Test
    func `the view model passes the requested size to the service`() async throws {
        let service = SpyPhotoService()
        let vm = PhotoViewModel(service: service)
        await vm.load()

        _ = try await vm.loadThumbnail(for: #require(vm.photos.first), pixelSize: CGSize(width: 1170, height: 600))

        #expect(service.requestedSizes == [CGSize(width: 1170, height: 600)])
    }
}
