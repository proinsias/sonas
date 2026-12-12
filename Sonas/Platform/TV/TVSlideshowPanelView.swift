import SwiftUI

// MARK: - TVSlideshowPanelView (T026)

/// Full-bleed photo slideshow tile. Advances every 10 seconds; the caption
/// sits in a glass capsule so it stays legible over any photo, in either theme.
struct TVSlideshowPanelView: View {
    @State private var selectedIndex = 0
    @State private var imageData: Data?

    let vm: PhotoViewModel

    private static let interval: TimeInterval = 10

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.panelBackground
            photoContent
            caption
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onReceive(Timer.publish(every: Self.interval, on: .main, in: .common).autoconnect()) { _ in
            guard !vm.photos.isEmpty else { return }
            selectedIndex = (selectedIndex + 1) % vm.photos.count
        }
        .task(id: selectedIndex) {
            await loadCurrentPhoto()
        }
        .accessibilityLabel("Family Photos")
        .accessibilityValue("Photo \(selectedIndex + 1) of \(vm.photos.count)")
    }

    @ViewBuilder
    private var photoContent: some View {
        if let data = imageData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else if vm.isLoading {
            ProgressView()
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
        .opacity(imageData == nil ? 0 : 1)
        .accessibilityHidden(true)
    }

    private func loadCurrentPhoto() async {
        guard !vm.photos.isEmpty else {
            imageData = nil
            return
        }
        let index = min(selectedIndex, vm.photos.count - 1)
        // A failed load keeps the photo already on screen.
        guard let data = try? await vm.loadFullImage(for: vm.photos[index]) else { return }
        withAnimation(.easeInOut(duration: 0.6)) {
            imageData = data
        }
    }
}
