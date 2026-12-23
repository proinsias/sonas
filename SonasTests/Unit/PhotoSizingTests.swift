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
        /// What each load returns. Empty data is never cached.
        var reply = Data()

        func fetchRecentPhotos(limit _: Int) async throws -> [Photo] {
            PhotoServiceMock.fixtures
        }

        func loadThumbnail(for _: Photo, size: CGSize) async throws -> Data {
            requestedSizes.append(size)
            return reply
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

    @Test
    func `given a photo already loaded at a size when it is shown again then the service is not asked again`(
    ) async throws {
        let service = SpyPhotoService()
        service.reply = Data(count: 1000)
        let vm = PhotoViewModel(service: service)
        await vm.load()
        let photo = try #require(vm.photos.first)

        _ = try await vm.loadThumbnail(for: photo, pixelSize: CGSize(width: 600, height: 400))
        _ = try await vm.loadThumbnail(for: photo, pixelSize: CGSize(width: 600, height: 400))
        _ = try await vm.loadThumbnail(for: photo, pixelSize: CGSize(width: 1200, height: 800))

        #expect(service.requestedSizes == [CGSize(width: 600, height: 400), CGSize(width: 1200, height: 800)])
    }
}

// MARK: - PhotoDecoderTests

@MainActor
@Suite("Photo decoding")
struct PhotoDecoderTests {
    @Test
    func `given photo data when the view model decodes it then the image has the photo's size`() async throws {
        let vm = PhotoViewModel(service: PhotoServiceMock())
        await vm.load()
        let photo = try #require(vm.photos.first)

        let image = try await vm.image(for: photo, pixelSize: CGSize(width: 40, height: 30))

        let size = try #require(image?.size)
        #expect(abs(size.width / size.height - 40.0 / 30.0) < 0.001)
    }

    @Test
    func `given data that is not an image when it is decoded then there is no image`() async {
        #expect(await PhotoDecoder.image(from: Data("not a photo".utf8)) == nil)
    }
}

// MARK: - PhotoDataCacheTests

@Suite("Photo data cache")
struct PhotoDataCacheTests {
    private func key(_ id: String) -> PhotoDataCache.Key {
        .fullSize(photoID: id)
    }

    @Test
    func `given the limit is reached when another photo is kept then the least recently used one goes`() {
        var cache = PhotoDataCache(byteLimit: 10)
        cache.insert(Data(count: 4), for: key("a"))
        cache.insert(Data(count: 4), for: key("b"))
        _ = cache.data(for: key("a")) // "a" is now the most recent

        cache.insert(Data(count: 4), for: key("c"))

        #expect(cache.data(for: key("a")) != nil)
        #expect(cache.data(for: key("b")) == nil)
        #expect(cache.data(for: key("c")) != nil)
        #expect(cache.totalBytes == 8)
    }

    @Test
    func `given empty or oversized data when kept then it is not stored`() {
        var cache = PhotoDataCache(byteLimit: 10)
        cache.insert(Data(), for: key("empty"))
        cache.insert(Data(count: 11), for: key("huge"))

        #expect(cache.isEmpty)
        #expect(cache.totalBytes == 0)
    }

    @Test
    func `given the same photo kept twice then it is counted once`() {
        var cache = PhotoDataCache(byteLimit: 10)
        cache.insert(Data(count: 4), for: key("a"))
        cache.insert(Data(count: 6), for: key("a"))

        #expect(cache.count == 1)
        #expect(cache.totalBytes == 6)
    }

    @Test
    func `given the album changes then photos no longer in it are dropped`() {
        var cache = PhotoDataCache(byteLimit: 100)
        cache.insert(Data(count: 4), for: key("kept"))
        cache.insert(Data(count: 4), for: key("removed"))

        cache.keepOnly(photoIDs: ["kept"])

        #expect(cache.count == 1)
        #expect(cache.totalBytes == 4)
    }
}
