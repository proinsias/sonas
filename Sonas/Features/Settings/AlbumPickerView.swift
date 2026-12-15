import SwiftUI
#if os(macOS)
    import AppKit
#endif

// MARK: - AlbumPickerView

struct AlbumPickerView: View {
    var photoVM: PhotoViewModel
    @Binding var isPresented: Bool
    @State private var albums: [AlbumItem] = []
    @State private var isLoading = true
    @State private var isAccessDenied = false

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading albums…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isAccessDenied {
                    ContentUnavailableView {
                        Label("Photo Access Needed", systemImage: "photo.on.rectangle")
                    } description: {
                        Text(Self.deniedMessage)
                    } actions: {
                        #if os(macOS)
                            Button("Open System Settings") { Self.openPhotosPrivacySettings() }
                        #endif
                    }
                } else if albums.isEmpty {
                    ContentUnavailableView(
                        "No Albums Found",
                        systemImage: "photo.on.rectangle",
                        description: Text("Sonas found no albums with photos in your photo library.")
                    )
                } else {
                    List(albums) { album in
                        Button {
                            Task { await photoVM.selectAlbum(album) }
                            isPresented = false
                        } label: {
                            HStack {
                                Text(album.name)
                                    .foregroundStyle(Color.primary)
                                Spacer()
                                Text("\(album.count)")
                                    .foregroundStyle(Color.secondaryLabel)
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Select Album")
            #if !os(macOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isPresented = false }
                    }
                }
        }
        #if os(macOS)
        // A Mac sheet is as big as its content, and a List has no natural height, so without this the
        // albums collapse to nothing.
        .frame(minWidth: 380, minHeight: 440)
        #endif
        .task { await loadAlbums() }
    }

    private static var deniedMessage: String {
        #if os(macOS)
            "Allow Sonas to access Photos in System Settings, under Privacy & Security."
        #else
            "Grant photo access in Settings to see your albums."
        #endif
    }

    #if os(macOS)
        private static func openPhotosPrivacySettings() {
            guard let url = URL(
                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos"
            ) else { return }
            NSWorkspace.shared.open(url)
        }
    #endif

    private func loadAlbums() async {
        do {
            albums = try await AlbumCatalog.load()
            SonasLogger.photos.info("AlbumPicker: loaded \(albums.count) albums")
        } catch AlbumCatalog.LoadError.permissionDenied {
            SonasLogger.photos.error("AlbumPicker: photo access refused")
            isAccessDenied = true
        } catch {
            SonasLogger.photos.error("AlbumPicker: album load failed: \(error.localizedDescription)")
        }
        isLoading = false
    }
}
