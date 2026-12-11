import MapKit
import SwiftUI

// MARK: - Location Detail (T023)

struct TVLocationDetailView: View {
    let vm: LocationViewModel
    @State private var position: MapCameraPosition = .automatic

    private var membersWithLocation: [FamilyMember] {
        vm.members.filter { $0.location != nil }
    }

    var body: some View {
        HStack(spacing: 0) {
            Map(position: $position) {
                ForEach(membersWithLocation) { member in
                    if let loc = member.location {
                        Marker(member.displayName, coordinate: loc.coordinate)
                    }
                }
            }
            .mapStyle(.standard)
            .frame(maxWidth: .infinity)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(vm.members) { member in
                        TVMemberRow(member: member)
                            .tvFocusableRow()
                    }
                }
                .padding(32)
            }
            .frame(width: 460)
            .background(Color.panelBackground)
        }
        .ignoresSafeArea(edges: .all)
    }
}

struct TVMemberRow: View {
    let member: FamilyMember

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: member.isStale ? "location.slash.fill" : "location.fill")
                .font(.title2)
                .foregroundStyle(member.isStale ? Color.secondaryLabel : Color.accent)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(member.displayName)
                    .font(.headline)
                if let loc = member.location {
                    Text(loc.ageLabel)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondaryLabel)
                        .lineLimit(2)
                } else {
                    Text("Location unavailable")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondaryLabel)
                }
            }
        }
        .padding(16)
        .background(Color.panelBackground.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Photo Detail (T024)

struct TVPhotoDetailView: View {
    let vm: PhotoViewModel
    @State private var selectedIndex = 0
    @State private var imageData: Data?
    @State private var isChoosingAlbum = false
    @State private var isPlaying = false
    @FocusState private var isFocused: Bool

    private static let slideshowInterval: Duration = .seconds(10)

    var body: some View {
        Group {
            if vm.photos.isEmpty, !vm.isLoading {
                emptyState
            } else {
                viewer
            }
        }
        .fullScreenCover(isPresented: $isChoosingAlbum) {
            TVAlbumPickerView(photoVM: vm, isPresented: $isChoosingAlbum)
        }
        .onChange(of: vm.photos.count) { selectedIndex = 0 }
    }

    /// No album chosen yet (or it's empty): the first thing to do is pick one.
    private var emptyState: some View {
        VStack(spacing: Layout.spacingL) {
            Image(systemName: Icon.photos)
                .font(.system(size: 72))
                .foregroundStyle(Color.secondaryLabel)
                .accessibilityHidden(true)
            Text(vm.selectedAlbumName == nil ? "Choose a photo album" : "This album has no photos")
                .font(.title2.weight(.semibold))
            Text("Pick the album the slideshow should play. It's remembered on this Apple TV.")
                .font(.callout)
                .foregroundStyle(Color.secondaryLabel)
            Button("Choose Album") { isChoosingAlbum = true }
                .accessibilityIdentifier("ChooseAlbumButton")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var viewer: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let data = imageData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: selectedIndex)
            } else {
                ProgressView()
                    .tint(.white)
            }

            if vm.photos.count > 1 {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        ForEach(0 ..< min(vm.photos.count, 20), id: \.self) { idx in
                            Circle()
                                .fill(idx == selectedIndex ? Color.white : Color.white.opacity(0.35))
                                .frame(width: 8, height: 8)
                        }
                    }
                    .padding(.bottom, 40)
                }
            }

            VStack(alignment: .trailing, spacing: Layout.spacingS) {
                HStack {
                    Spacer()
                    Button("Choose Album") { isChoosingAlbum = true }
                }
                Label(
                    isPlaying ? "Play/Pause: pause slideshow" : "Play/Pause: start slideshow",
                    systemImage: isPlaying ? "pause.circle" : "play.circle"
                )
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                Spacer()
            }
            .padding(Layout.spacingM)
        }
        .focusable()
        .focused($isFocused)
        #if os(tvOS)
            .onMoveCommand { direction in
                switch direction {
                case .left: moveToPrevious()
                case .right: moveToNext()
                default: break
                }
            }
            .onPlayPauseCommand { isPlaying.toggle() }
        #endif
            .task(id: selectedIndex) { await loadCurrentPhoto() }
            .task(id: isPlaying) { await advanceWhilePlaying() }
            .onAppear { isFocused = true }
    }

    private func moveToPrevious() {
        guard selectedIndex > 0 else { return }
        selectedIndex -= 1
    }

    private func moveToNext() {
        guard selectedIndex < vm.photos.count - 1 else { return }
        selectedIndex += 1
    }

    /// While playing, shows the next photo every few seconds and wraps from the last to the first.
    /// Cancelled (and restarted) whenever `isPlaying` changes.
    private func advanceWhilePlaying() async {
        while isPlaying, !Task.isCancelled {
            try? await Task.sleep(for: Self.slideshowInterval)
            guard isPlaying, !Task.isCancelled, !vm.photos.isEmpty else { return }
            selectedIndex = (selectedIndex + 1) % vm.photos.count
        }
    }

    private func loadCurrentPhoto() async {
        guard !vm.photos.isEmpty else { return }
        // Keep the previous photo on screen until the next one arrives.
        if let data = try? await vm.loadFullImage(for: vm.photos[selectedIndex]) {
            imageData = data
        }
    }
}

// MARK: - Now Playing Detail

struct TVNowPlayingDetailView: View {
    let track: NowPlayingTrack?
    let jamLink: URL?

    var body: some View {
        HStack(spacing: 96) {
            trackColumn
            if let jamLink {
                VStack(spacing: 24) {
                    // Large enough to scan from the sofa.
                    QRCodeView(url: jamLink, side: 480, accessibilityText: "Spotify Jam QR code")
                        .accessibilityIdentifier("JamQRCode")
                    Text("Scan to join the Jam")
                        .font(.title2)
                        .foregroundStyle(Color.secondaryLabel)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var trackColumn: some View {
        VStack(spacing: 32) {
            if let track {
                Image(systemName: "music.note.list")
                    .font(.system(size: 80))
                    .foregroundStyle(Color.accent)
                Text(track.title)
                    .font(.largeTitle)
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 80)
                Text(track.artistName)
                    .font(.title2)
                    .foregroundStyle(Color.secondaryLabel)
            } else {
                Image(systemName: "music.note.slash")
                    .font(.system(size: 80))
                    .foregroundStyle(Color.secondaryLabel)
                Text("Nothing Playing")
                    .font(.largeTitle)
                    .foregroundStyle(Color.secondaryLabel)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
