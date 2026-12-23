#if os(macOS)
    import AppKit
#else
    import UIKit
#endif
import Foundation
@preconcurrency import Photos

// MARK: - PhotoServiceProtocol (T061)

@MainActor
protocol PhotoServiceProtocol: AnyObject, Sendable {
    func fetchRecentPhotos(limit: Int) async throws -> [Photo]
    func loadThumbnail(for photo: Photo, size: CGSize) async throws -> Data
    func loadFullImage(for photo: Photo) async throws -> Data
    func selectSharedAlbum() async throws -> String // Returns album display name
    var selectedAlbumName: String? { get }
}

// MARK: - PhotoServiceError

enum PhotoServiceError: LocalizedError {
    case permissionDenied
    case albumNotFound
    case albumEmpty
    case imageLoadFailed

    var errorDescription: String? {
        switch self {
        case .permissionDenied: "Photo library access is required to show the family gallery."
        case .albumNotFound: "The selected album could not be found. Re-select in Settings."
        case .albumEmpty: "The selected album is empty. Add photos to see them here."
        case .imageLoadFailed: "Could not load photo."
        }
    }
}

// MARK: - PhotoService (T063)

@MainActor
final class PhotoService: NSObject, PhotoServiceProtocol, PHPhotoLibraryChangeObserver {
    var selectedAlbumName: String? {
        AppConfiguration.shared.selectedAlbumName
    }

    private var changeObservationTask: Task<Void, Never>?
    private var onAlbumChanged: (() -> Void)?

    override init() {
        super.init()
        PHPhotoLibrary.shared().register(self)
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    // MARK: - PhotoServiceProtocol

    func fetchRecentPhotos(limit: Int = 20) async throws -> [Photo] {
        guard await PhotoAccess.shared.ensureAccess() else {
            throw PhotoServiceError.permissionDenied
        }

        guard let albumID = AppConfiguration.shared.selectedAlbumIdentifier else {
            return []
        }

        let collections = PHAssetCollection.fetchAssetCollections(
            withLocalIdentifiers: [albumID],
            options: nil,
        )
        guard let album = collections.firstObject else {
            throw PhotoServiceError.albumNotFound
        }

        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        fetchOptions.fetchLimit = limit
        let assets = PHAsset.fetchAssets(in: album, options: fetchOptions)

        // swiftlint:disable:next empty_count
        guard assets.count != 0 else { // PHFetchResult lacks isEmpty before iOS 18 (SONAS-001)
            throw PhotoServiceError.albumEmpty
        }

        var photos: [Photo] = []
        assets.enumerateObjects { asset, _, _ in
            photos.append(Photo(
                id: asset.localIdentifier,
                creationDate: asset.creationDate,
                width: asset.pixelWidth,
                height: asset.pixelHeight,
                contributorName: nil,
            ))
        }
        SonasLogger.photos.info("PhotoService: fetched \(photos.count) photos")
        return photos
    }

    /// Largest size a full-screen photo is requested at: a 4K display, in pixels.
    static let fullImagePixelSize = CGSize(width: 3840, height: 2160)

    /// JPEG quality for photos handed to the views (and the Top Shelf file).
    private static let jpegQuality: CGFloat = 0.85

    func loadThumbnail(for photo: Photo, size: CGSize = CGSize(width: 400, height: 400)) async throws -> Data {
        try await loadImageData(for: photo, size: size, contentMode: .aspectFill)
    }

    func loadFullImage(for photo: Photo) async throws -> Data {
        try await loadImageData(for: photo, size: Self.fullImagePixelSize, contentMode: .aspectFit)
    }

    private func loadImageData(
        for photo: Photo, size: CGSize, contentMode: PHImageContentMode
    ) async throws -> Data {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [photo.id], options: nil)
        guard let asset = assets.firstObject else { throw PhotoServiceError.imageLoadFailed }

        let rendered = try await render(asset, size: size, contentMode: contentMode)
        // Photos hands the image over on the main thread; encoding a large photo there took tens of
        // milliseconds per photo, a visible hitch with the carousel moving every 10 seconds.
        let quality = Self.jpegQuality
        let data = await Task.detached(priority: .userInitiated) {
            rendered.image.jpegData(compressionQuality: quality)
        }.value
        guard let data else { throw PhotoServiceError.imageLoadFailed }
        return data
    }

    /// The final (not degraded) image Photos renders for `asset`.
    private func render(
        _ asset: PHAsset, size: CGSize, contentMode: PHImageContentMode
    ) async throws -> UncheckedImage {
        try await withCheckedThrowingContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .opportunistic
            options.isNetworkAccessAllowed = true
            options.isSynchronous = false

            PHImageManager.default().requestImage(
                for: asset,
                targetSize: size,
                contentMode: contentMode,
                options: options,
            ) { image, info in
                if let degraded = info?[PHImageResultIsDegradedKey] as? Bool, degraded { return }
                if let image {
                    continuation.resume(returning: UncheckedImage(image: image))
                } else {
                    continuation.resume(throwing: PhotoServiceError.imageLoadFailed)
                }
            }
        }
    }

    func selectSharedAlbum() async throws -> String {
        // Album picker presented from SettingsView via PHPickerViewController
        // Returns album name after user selection; actual UI in SettingsView T092
        AppConfiguration.shared.selectedAlbumName ?? ""
    }

    // MARK: - PHPhotoLibraryChangeObserver

    nonisolated func photoLibraryDidChange(_: PHChange) {
        Task { @MainActor in
            SonasLogger.photos.info("PhotoService: library changed — triggering re-fetch")
            onAlbumChanged?()
        }
    }

    func onAlbumChanged(_ handler: @escaping () -> Void) {
        onAlbumChanged = handler
    }
}

// MARK: - UncheckedImage

/// An image handed between threads. `UIImage` and `NSImage` are not marked `Sendable` everywhere Sonas runs,
/// but an image that nothing mutates after it is made is safe to read from another thread.
struct UncheckedImage: @unchecked Sendable {
    let image: PlatformImage
}

// MARK: - PhotoDecoder

/// Turns photo data into an image ready to draw, off the main actor.
///
/// `UIImage(data:)` only parses the header; the pixels were decoded on the main thread the first time the view
/// drew the photo. `preparingForDisplay()` decodes them here instead. (The Mac has no equivalent, so there the
/// image decodes when drawn, as before.)
enum PhotoDecoder {
    /// Wrapped, so a caller on an actor can unwrap it there.
    static func image(from data: Data) async -> UncheckedImage? {
        await Task.detached(priority: .userInitiated) { () -> UncheckedImage? in
            #if os(macOS)
                return NSImage(data: data).map { UncheckedImage(image: $0) }
            #else
                return UIImage(data: data).map { UncheckedImage(image: $0.preparingForDisplay() ?? $0) }
            #endif
        }.value
    }
}
