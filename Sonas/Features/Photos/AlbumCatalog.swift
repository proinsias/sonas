@preconcurrency import Photos

// MARK: - AlbumItem

/// A selectable photo album.
struct AlbumItem: Identifiable, Equatable {
    /// `PHAssetCollection.localIdentifier` — only meaningful on the device that produced it, which
    /// is why the Apple TV has its own album picker rather than inheriting the iPhone's choice.
    let id: String
    let name: String
    let count: Int
}

// MARK: - AlbumCatalog

/// Lists the albums the user can pick from: their own albums plus "Recents" (the user library
/// smart album), non-empty only, sorted by name. Shared by the iOS/Mac Settings picker and the tvOS picker.
enum AlbumCatalog {
    enum LoadError: Error, Equatable {
        case permissionDenied
    }

    /// Requests Photos access if needed, then returns the albums.
    /// - Throws: `LoadError.permissionDenied` when access is refused.
    static func load() async throws -> [AlbumItem] {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { throw LoadError.permissionDenied }

        var result: [AlbumItem] = []
        let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        userAlbums.enumerateObjects { collection, _, _ in
            if let item = item(for: collection) { result.append(item) }
        }
        let smartAlbums = PHAssetCollection.fetchAssetCollections(
            with: .smartAlbum,
            subtype: .smartAlbumUserLibrary,
            options: nil
        )
        smartAlbums.enumerateObjects { collection, _, _ in
            if let item = item(for: collection) { result.append(item) }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func item(for collection: PHAssetCollection) -> AlbumItem? {
        let count = PHAsset.fetchAssets(in: collection, options: nil).count
        // swiftlint:disable:next empty_count
        guard count > 0, let title = collection.localizedTitle else { return nil } // SONAS-001
        return AlbumItem(id: collection.localIdentifier, name: title, count: count)
    }
}
