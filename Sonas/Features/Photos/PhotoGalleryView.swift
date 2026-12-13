import SwiftUI

// MARK: - PhotoGalleryView (T066)

// Auto-advancing carousel (crossfades every `advanceInterval`).
// Tap → full-screen viewer with swipe-through navigation.

struct PhotoGalleryView: View {
    @State var viewModel: PhotoViewModel
    @State private var selectedIndex: Int = 0
    @State private var isFullScreen: Bool = false
    @Namespace private var zoomNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Time each photo stays on screen.
    static let advanceInterval: Duration = .seconds(10)

    var body: some View {
        PanelView(title: "Photos", icon: Icon.photos, tint: AppSection.photos.tint) {
            content
                .panelContentFrame(expandedScale: 2.6)
        }
        .task { await viewModel.load() }
        .photoViewer(isPresented: $isFullScreen, zoomFrom: reduceMotion ? nil : zoomNamespace) {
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
            skeleton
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

    /// The loading state is the carousel's own grey block, so the card keeps its size when the first photo arrives.
    private var skeleton: some View {
        Color.secondaryLabel.opacity(0.15)
            .clipShape(RoundedRectangle(cornerRadius: Layout.spacingM, style: .continuous))
            .skeleton(panelName: "Photos")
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
            .photoZoomSource(in: reduceMotion ? nil : zoomNamespace)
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
    /// `.fill` crops to cover a card; `.fit` shows the whole photo in the viewer.
    var contentMode: ContentMode = .fill
    @Environment(\.displayScale) private var displayScale
    @State private var image: PlatformImage?
    @State private var shownPhotoID: String?
    @State private var viewSize: CGSize = .zero

    /// What to load: this photo, at the size this view is drawn at on this screen.
    private struct Request: Hashable {
        let photoID: String
        let pixelSize: CGSize
    }

    private var request: Request {
        Request(photoID: photo.id, pixelSize: PhotoViewModel.pixelSize(for: viewSize, scale: displayScale))
    }

    var body: some View {
        ZStack {
            Color.secondaryLabel.opacity(0.15)
            if let image {
                Image(platformImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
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
        .onGeometryChange(for: CGSize.self, of: \.size) { viewSize = $0 }
        // Keyed on the photo and the size, so a new photo reloads, and so does a card that was first
        // measured small and then grew. The old image stays up until the new one arrives.
        .task(id: request) {
            guard viewSize != .zero else { return }
            let request = request
            let data = try? await viewModel.loadThumbnail(for: photo, pixelSize: request.pixelSize)
            guard !Task.isCancelled else { return }
            let loaded = data.flatMap { PlatformImage(data: $0) }
            withAnimation(.easeInOut(duration: 0.6)) {
                image = loaded
                shownPhotoID = photo.id
            }
        }
    }
}

// MARK: - photoViewer

private enum PhotoZoom {
    static let sourceID = "photo-carousel"
}

private extension View {
    /// The photo viewer: edge to edge on iOS and iPadOS, a sheet where there is no full-screen cover.
    /// On iOS 18 and later the viewer zooms out of the carousel (`zoomFrom`); nil skips the zoom.
    @ViewBuilder
    func photoViewer(
        isPresented: Binding<Bool>,
        zoomFrom namespace: Namespace.ID?,
        @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        #if os(iOS)
            fullScreenCover(isPresented: isPresented) {
                content().photoZoomDestination(in: namespace)
            }
        #else
            sheet(isPresented: isPresented, content: content)
        #endif
    }

    /// Marks the carousel as where the viewer zooms from. Only iOS 18 and later has zoom transitions.
    @ViewBuilder
    func photoZoomSource(in namespace: Namespace.ID?) -> some View {
        #if os(iOS)
            if #available(iOS 18.0, *), let namespace {
                matchedTransitionSource(id: PhotoZoom.sourceID, in: namespace)
            } else {
                self
            }
        #else
            self
        #endif
    }

    @ViewBuilder
    func photoZoomDestination(in namespace: Namespace.ID?) -> some View {
        #if os(iOS)
            if #available(iOS 18.0, *), let namespace {
                navigationTransition(.zoom(sourceID: PhotoZoom.sourceID, in: namespace))
            } else {
                self
            }
        #else
            self
        #endif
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
                    AsyncPhotoView(photo: photo, viewModel: viewModel, contentMode: .fit)
                        .tag(index)
                        .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                }
            }
            #if !os(macOS)
            .tabViewStyle(.page)
            #endif
            .background(Color.black)
            #if !os(macOS)
                // The viewer is black, so the bar is dark too: a light bar under the white Close button made it
                // unreadable in light mode.
                .toolbarBackground(Color.black, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
            #endif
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
