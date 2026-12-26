import SwiftUI

// MARK: - TVSlideshowPanelView (T026)

/// Full-bleed photo slideshow tile. Advances every 10 seconds; the caption
/// sits in a glass capsule so it stays legible over any photo, in either theme.
struct TVSlideshowPanelView: View {
    @State private var selectedIndex = 0
    /// Decoded off the main actor when it loads; decoding the 4K data in `body` redid it on every redraw.
    @State private var image: UIImage?

    let vm: PhotoViewModel

    private static let interval: TimeInterval = 10

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.panelBackground
            photoContent
            caption
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A timer publisher made in `body` was remade, and so restarted, each time the photo changed.
        .task { await advance() }
        .task(id: TVSlideshow.photoID(at: selectedIndex, in: vm.photos)) {
            await loadCurrentPhoto()
        }
        .accessibilityLabel("Family Photos")
        .accessibilityValue(
            "Photo \(TVSlideshow.clampedIndex(selectedIndex, in: vm.photos) + 1) of \(vm.photos.count)"
        )
    }

    @ViewBuilder
    private var photoContent: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else if vm.isLoading {
            ProgressView()
        } else if let error = vm.error {
            // Photos access denied or the album gone: choosing an album or "no photos" would mislead.
            TVPlaceholder(icon: Icon.error, message: error.title)
        } else {
            TVPlaceholder(
                icon: Icon.photos,
                message: vm.selectedAlbumName == nil ? "Select to choose a photo album" : "No photos in this album"
            )
        }
    }

    /// Dark glass with white text, regardless of theme, because it sits over a photo.
    private var caption: some View {
        HStack(spacing: Layout.spacingS) {
            Image(systemName: Icon.photos)
                .accessibilityHidden(true)
            Text(vm.selectedAlbumName ?? "Family Photos")
                .lineLimit(1)
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(Color.white)
        .padding(.horizontal, Layout.spacingM)
        .padding(.vertical, Layout.spacingS)
        .environment(\.colorScheme, .dark)
        .sonasGlassCapsule()
        .padding(Layout.panelPadding)
        .opacity(image == nil ? 0 : 1)
        .accessibilityHidden(true)
    }

    private func loadCurrentPhoto() async {
        guard !vm.photos.isEmpty else {
            image = nil
            return
        }
        let index = TVSlideshow.clampedIndex(selectedIndex, in: vm.photos)
        // A failed load keeps the photo already on screen.
        guard let loaded = try? await vm.fullImage(for: vm.photos[index]) else { return }
        withAnimation(.easeInOut(duration: 0.6)) {
            image = loaded
        }
    }

    /// Moves to the next photo every `interval` until the tile goes away.
    private func advance() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Self.interval))
            guard !Task.isCancelled, !vm.photos.isEmpty else { continue }
            selectedIndex = (selectedIndex + 1) % vm.photos.count
        }
    }
}

// MARK: - TVSlideshow

/// Which photo the Apple TV's slideshow tile and photo viewer show.
enum TVSlideshow {
    /// `index` kept within `photos`; 0 while the list is empty.
    static func clampedIndex(_ index: Int, in photos: [Photo]) -> Int {
        min(max(index, 0), max(photos.count - 1, 0))
    }

    /// The id of the photo at `index` (clamped to the list), or nil while the list is empty.
    ///
    /// The views load their photo when this changes, not only when the index does: the photos arrive after the
    /// tile first appears, a one-photo album never changes the index, and a newly chosen album can start at the
    /// index the old one was on.
    static func photoID(at index: Int, in photos: [Photo]) -> String? {
        photos.isEmpty ? nil : photos[clampedIndex(index, in: photos)].id
    }
}
