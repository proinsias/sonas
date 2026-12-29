import SwiftUI

// MARK: - TVAlbumPickerView

/// Lets the Apple TV choose which photo album feeds the slideshow.
///
/// The Apple TV needs its own choice: the iPhone stores a `PHAssetCollection.localIdentifier`, and
/// those identifiers are only valid on the device that produced them.
struct TVAlbumPickerView: View {
    let photoVM: PhotoViewModel
    @Binding var isPresented: Bool

    private enum LoadState: Equatable {
        case loading
        case loaded([AlbumItem])
        case denied
    }

    @State private var state: LoadState = .loading

    var body: some View {
        NavigationStack {
            Group {
                switch state {
                case .loading:
                    ProgressView("Loading albums…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .denied:
                    message(
                        icon: "lock.shield",
                        title: "Photos Access Needed",
                        detail: "Allow Sonas to access Photos in Settings > Privacy & Security > Photos."
                    )
                case let .loaded(albums) where albums.isEmpty:
                    message(
                        icon: "photo.on.rectangle",
                        title: "No Albums Found",
                        detail: "Turn on iCloud Photos on this Apple TV (Settings > Users & Accounts) to see "
                            + "your albums and Shared Albums."
                    )
                case let .loaded(albums):
                    List(albums) { album in
                        Button {
                            Task { await photoVM.selectAlbum(album) }
                            isPresented = false
                        } label: {
                            HStack {
                                Text(album.name)
                                Spacer()
                                // By id, as the choice is stored: a user album and a Shared Album can share a name.
                                if album.id == AppConfiguration.shared.selectedAlbumIdentifier {
                                    Image(systemName: "checkmark").accessibilityLabel("Selected")
                                }
                                Text("\(album.count)")
                                    .foregroundStyle(Color.secondaryLabel)
                            }
                        }
                        .accessibilityIdentifier("TVAlbumRow")
                    }
                }
            }
            .navigationTitle("Choose Album")
        }
        .task { await load() }
        .accessibilityIdentifier("TVAlbumPicker")
    }

    private func load() async {
        do {
            state = try await .loaded(AlbumCatalog.load())
        } catch {
            state = .denied
        }
    }

    private func message(icon: String, title: String, detail: String) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(detail)
        } actions: {
            Button("Close") { isPresented = false }
        }
    }
}
