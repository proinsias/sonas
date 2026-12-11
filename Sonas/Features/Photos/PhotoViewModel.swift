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
            photos = try await service.fetchRecentPhotos(limit: 20)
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
        try await service.loadThumbnail(for: photo, size: pixelSize)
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

    func loadFullImage(for photo: Photo) async throws -> Data {
        try await service.loadFullImage(for: photo)
    }
}
