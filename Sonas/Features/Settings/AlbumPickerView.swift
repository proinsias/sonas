import SwiftUI

// MARK: - AlbumPickerView

struct AlbumPickerView: View {
    var photoVM: PhotoViewModel
    @Binding var isPresented: Bool
    @State private var albums: [AlbumItem] = []
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading albums…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if albums.isEmpty {
                    ContentUnavailableView(
                        "No Albums Found",
                        systemImage: "photo.on.rectangle",
                        description: Text("Grant photo access in Settings to see your albums."),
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
                    #if !os(macOS)
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Cancel") { isPresented = false }
                        }
                    #endif
                }
        }
        .task { await loadAlbums() }
    }

    private func loadAlbums() async {
        albums = await (try? AlbumCatalog.load()) ?? []
        isLoading = false
    }
}
