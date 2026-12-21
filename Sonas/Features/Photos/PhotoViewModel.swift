import Foundation
import Observation

// MARK: - PhotoViewModel (T065)

@Observable
@MainActor
final class PhotoViewModel {
    private(set) var photos: [Photo] = []
    private(set) var isLoading: Bool = true
    private(set) var error: PanelError?
    private(set) var selectedAlbumName: String?

    private var hasLoaded = false
    private let service: any PhotoServiceProtocol
    /// Photos already loaded, so the carousel's second time round (and the viewer, and the ambient screen)
    /// does not ask Photos to render and re-encode the same image again.
    private var imageCache = PhotoDataCache(byteLimit: PhotoDataCache.defaultByteLimit)

    init(service: any PhotoServiceProtocol) {
        self.service = service
        selectedAlbumName = service.selectedAlbumName
        if let photoService = service as? PhotoService {
            photoService.onAlbumChanged { [weak self] in
                Task { await self?.reload() }
            }
        }
    }

    static func makeDefault() -> PhotoViewModel {
        let useMock = ProcessInfo.processInfo.environment["USE_MOCK_PHOTOS"] == "1"
        return PhotoViewModel(service: useMock ? PhotoServiceMock() : PhotoService())
    }

    func load() async {
        // Only the first load shows the skeleton; a refresh keeps the photos on screen.
        if !hasLoaded { isLoading = true }
        error = nil
        do {
            let fetched = try await service.fetchRecentPhotos(limit: 20)
            // The library reports every change on the device, most of which leave the album as it was.
            // Assigning an equal list would still redraw every view that reads it.
            if fetched != photos { photos = fetched }
            imageCache.keepOnly(photoIDs: Set(fetched.map(\.id)))
            selectedAlbumName = service.selectedAlbumName
        } catch PhotoServiceError.albumEmpty {
            photos = []
        } catch PhotoServiceError.permissionDenied {
            error = .permissionDenied
        } catch {
            self.error = PanelError(title: "Photos Unavailable", message: error.localizedDescription, isRetryable: true)
        }
        hasLoaded = true
        isLoading = false
    }

    /// Persists the chosen album and reloads the photos from it.
    func selectAlbum(_ album: AlbumItem) async {
        AppConfiguration.shared.selectedAlbumIdentifier = album.id
        AppConfiguration.shared.selectedAlbumName = album.name
        selectedAlbumName = album.name
        await reload()
    }

    func reload() async {
        await load()
    }

    func loadThumbnail(for photo: Photo, pixelSize: CGSize) async throws -> Data {
        let key = PhotoDataCache.Key(photoID: photo.id, width: Int(pixelSize.width), height: Int(pixelSize.height))
        if let cached = imageCache.data(for: key) { return cached }
        let data = try await service.loadThumbnail(for: photo, size: pixelSize)
        imageCache.insert(data, for: key)
        return data
    }

    /// The pixel size to request for a view of `viewSize` points: its size times the screen scale,
    /// rounded up to a step so a layout that settles over a few frames asks once, and capped.
    static func pixelSize(for viewSize: CGSize, scale: CGFloat) -> CGSize {
        func pixels(_ points: CGFloat) -> CGFloat {
            min(maxPixels, (points * scale / step).rounded(.up) * step)
        }
        return CGSize(width: pixels(viewSize.width), height: pixels(viewSize.height))
    }

    private static let step: CGFloat = 100
    private static let maxPixels: CGFloat = 4096

    /// The photo at `pixelSize`, decoded off the main actor and ready to draw.
    func image(for photo: Photo, pixelSize: CGSize) async throws -> PlatformImage? {
        try await PhotoDecoder.image(from: loadThumbnail(for: photo, pixelSize: pixelSize))?.image
    }

    /// The full-size photo, decoded off the main actor and ready to draw.
    func fullImage(for photo: Photo) async throws -> PlatformImage? {
        try await PhotoDecoder.image(from: loadFullImage(for: photo))?.image
    }

    func loadFullImage(for photo: Photo) async throws -> Data {
        let key = PhotoDataCache.Key.fullSize(photoID: photo.id)
        if let cached = imageCache.data(for: key) { return cached }
        let data = try await service.loadFullImage(for: photo)
        imageCache.insert(data, for: key)
        return data
    }
}

// MARK: - PhotoDataCache

/// Encoded photos kept in memory, least recently used first out, within a total size in bytes.
///
/// Compressed data rather than decoded images: a decoded 1200 x 800 photo takes about 4 MB, its JPEG about a
/// tenth of that, so a whole 20-photo album fits in a few megabytes.
///
/// ```swift
/// var cache = PhotoDataCache(byteLimit: 10)
/// cache.insert(Data(count: 6), for: .fullSize(photoID: "a"))
/// cache.insert(Data(count: 6), for: .fullSize(photoID: "b")) // "a" is dropped: 12 bytes is over the limit
/// ```
struct PhotoDataCache {
    /// One photo at one requested size in pixels.
    struct Key: Hashable {
        let photoID: String
        let width: Int
        let height: Int

        /// The full-size image (`PhotoServiceProtocol.loadFullImage`), which has no requested size.
        static func fullSize(photoID: String) -> Self {
            Self(photoID: photoID, width: 0, height: 0)
        }
    }

    /// The Apple TV shows 4K photos and has memory to spare; phones and iPads show card-sized ones.
    static var defaultByteLimit: Int {
        #if os(tvOS)
            64 * 1024 * 1024
        #else
            24 * 1024 * 1024
        #endif
    }

    let byteLimit: Int
    private(set) var totalBytes = 0
    private var entries: [Key: Data] = [:]
    /// Least recently used first.
    private var order: [Key] = []

    init(byteLimit: Int) {
        self.byteLimit = byteLimit
    }

    var count: Int {
        entries.count
    }

    var isEmpty: Bool {
        entries.isEmpty
    }

    /// The data for `key`, which then counts as just used.
    mutating func data(for key: Key) -> Data? {
        guard let data = entries[key] else { return nil }
        order.removeAll { $0 == key }
        order.append(key)
        return data
    }

    /// Keeps `data`, dropping the least recently used entries until the total fits. Empty data (a failed load)
    /// and data larger than the whole limit are not kept.
    mutating func insert(_ data: Data, for key: Key) {
        guard !data.isEmpty, data.count <= byteLimit else { return }
        remove(key)
        entries[key] = data
        order.append(key)
        totalBytes += data.count
        while totalBytes > byteLimit, let oldest = order.first {
            remove(oldest)
        }
    }

    /// Drops every photo not in `photoIDs`, for when the album changes.
    mutating func keepOnly(photoIDs: Set<String>) {
        for key in order where !photoIDs.contains(key.photoID) {
            remove(key)
        }
    }

    private mutating func remove(_ key: Key) {
        guard let old = entries.removeValue(forKey: key) else { return }
        totalBytes -= old.count
        order.removeAll { $0 == key }
    }
}
