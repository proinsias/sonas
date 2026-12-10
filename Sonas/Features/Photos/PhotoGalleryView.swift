import SwiftUI

// MARK: - PhotoGalleryView (T066)

// Auto-advancing carousel (crossfades every `advanceInterval`).
// Tap → full-screen modal sheet with swipe-through navigation.

struct PhotoGalleryView: View {
    @State var viewModel: PhotoViewModel
    @State private var selectedIndex: Int = 0
    @State private var isFullScreen: Bool = false

    /// Time each photo stays on screen.
    static let advanceInterval: Duration = .seconds(10)

    var body: some View {
        PanelView(title: "Photos", icon: Icon.photos, tint: AppSection.photos.tint) {
            content
                .panelContentFrame(expandedScale: 2.6)
        }
        .task { await viewModel.load() }
        .sheet(isPresented: $isFullScreen) {
            FullScreenPhotoView(
                photos: viewModel.photos,
                selectedIndex: $selectedIndex,
                viewModel: viewModel,
            )
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            LoadingStateView(rows: 1, showsLargeBlock: true)
        } else if let error = viewModel.error {
            ErrorStateView(error: error) { Task { await viewModel.reload() } }
        } else if viewModel.photos.isEmpty, viewModel.selectedAlbumName == nil {
            EmptyStateView(
                "No Album Selected",
                systemImage: Icon.photos,
                message: "Choose a shared album in Settings."
            ) {
                OpenSettingsButton()
            }
            .accessibilityElement(children: .contain)
        } else if viewModel.photos.isEmpty {
            EmptyStateView(
                "This Album Is Empty",
                systemImage: "photo.badge.plus",
                message: "Add photos to your shared album."
            )
            .accessibilityElement(children: .combine)
        } else {
            carousel
        }
    }

    // MARK: - Carousel

    /// Previously a `TimelineView` whose content advanced the index in `.onAppear`. That runs once
    /// (the view's identity never changes), so the carousel never moved past the second photo,
    /// and `AsyncPhotoView`'s id-less `.task` would not have reloaded the image anyway.
    private var carousel: some View {
        let photos = viewModel.photos
        // An album reload can shrink the list under a stale index; wrap rather than trap.
        let index = selectedIndex % photos.count
        return AsyncPhotoView(photo: photos[index], viewModel: viewModel)
            .clipShape(RoundedRectangle(cornerRadius: Layout.spacingM, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture { isFullScreen = true }
            .task(id: photos.count) { await autoAdvance() }
            .accessibilityElement()
            .accessibilityInfo("Photo gallery", hint: "Opens the photos full screen")
            .accessibilityValue("Photo \(index + 1) of \(photos.count)")
            .accessibilityAddTraits(.isButton)
    }

    /// Advances every `advanceInterval` until cancelled (view gone or photo count changed).
    /// Paused while the full-screen viewer is open, since both share `selectedIndex`.
    private func autoAdvance() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.advanceInterval)
            guard !Task.isCancelled, !isFullScreen, !viewModel.photos.isEmpty else { continue }
            selectedIndex = (selectedIndex + 1) % viewModel.photos.count
        }
    }
}

// MARK: - AsyncPhotoView

/// Loads and shows one photo. Keeps the previous image on screen until the next one has loaded,
/// then crossfades, so the carousel never flashes the grey placeholder between photos.
private struct AsyncPhotoView: View {
    let photo: Photo
    let viewModel: PhotoViewModel
    @State private var image: PlatformImage?
    @State private var shownPhotoID: String?

    var body: some View {
        ZStack {
            Color.secondaryLabel.opacity(0.15)
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(shownPhotoID)
                    .transition(.opacity)
            } else {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(Color.secondaryLabel)
                    .accessibilityHidden(true)
            }
        }
        .clipped()
        // Keyed on the photo, so a new photo reloads (the old `.task` had no id and never did).
        .task(id: photo.id) {
            let data = try? await viewModel.loadThumbnail(for: photo)
            guard !Task.isCancelled else { return }
            let loaded = data.flatMap { PlatformImage(data: $0) }
            withAnimation(.easeInOut(duration: 0.6)) {
                image = loaded
                shownPhotoID = photo.id
            }
        }
    }
}

// MARK: - FullScreenPhotoView

private struct FullScreenPhotoView: View {
    let photos: [Photo]
    @Binding var selectedIndex: Int
    let viewModel: PhotoViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TabView(selection: $selectedIndex) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    AsyncPhotoView(photo: photo, viewModel: viewModel)
                        .tag(index)
                        .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                }
            }
            #if !os(macOS)
            .tabViewStyle(.page)
            #endif
            .background(Color.black)
            .navigationTitle("Photo \(selectedIndex + 1) of \(photos.count)")
            #if !os(macOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    #if !os(macOS)
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Close") { dismiss() }
                                .foregroundStyle(.white)
                        }
                    #else
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Close") { dismiss() }
                        }
                    #endif
                }
        }
    }
}
