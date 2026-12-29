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
        if vm.members.isEmpty, !vm.isLoading {
            // An empty map and list said nothing; this says why, as the home tile does.
            ContentUnavailableView(
                vm.error?.title ?? "No One Sharing Yet",
                systemImage: Icon.locationUnavailable,
                description: Text(vm.error?.message ?? "Share location from the Sonas iPhone app.")
            )
        } else {
            membersMap
        }
    }

    private var membersMap: some View {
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
        // Ages and staleness come from the clock, so redraw each minute even with no new location.
        TimelineView(.everyMinute) { _ in
            HStack(spacing: 16) {
                MemberAvatar(id: member.id, name: member.displayName, isStale: member.isStale, size: 56)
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
}

// MARK: - Photo Detail (T024)

struct TVPhotoDetailView: View {
    let vm: PhotoViewModel
    @State private var selectedIndex = 0
    /// Decoded off the main actor when it loads, not in `body`.
    @State private var image: UIImage?
    @State private var isChoosingAlbum = false
    @State private var isPlaying = false
    @FocusState private var isFocused: Bool
    /// This screen takes the remote's presses itself, so they never reach `BurnInProtection`'s own handler.
    @Environment(\.noteBurnInActivity) private var noteBurnInActivity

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
        // The whole list, not its count: albums are fetched 20 photos at a time, so a newly chosen album is
        // usually the same length as the old one.
        .onChange(of: vm.photos) { selectedIndex = 0 }
    }

    /// No album chosen yet (or it's empty): the first thing to do is pick one.
    private var emptyState: some View {
        ContentUnavailableView {
            // A permission or album error says what went wrong rather than "no photos".
            Label(
                vm.error?.title ?? (vm.selectedAlbumName == nil ? "Choose a photo album" : "This album has no photos"),
                systemImage: Icon.photos
            )
        } description: {
            Text("Pick the album the slideshow should play. It's remembered on this Apple TV.")
        } actions: {
            Button("Choose Album") { isChoosingAlbum = true }
                .accessibilityIdentifier("ChooseAlbumButton")
        }
    }

    private var viewer: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image {
                Image(uiImage: image)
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
                noteBurnInActivity?()
                switch direction {
                case .left: moveToPrevious()
                case .right: moveToNext()
                default: break
                }
            }
            .onPlayPauseCommand {
                noteBurnInActivity?()
                isPlaying.toggle()
            }
        #endif
            .task(id: TVSlideshow.photoID(at: selectedIndex, in: vm.photos)) { await loadCurrentPhoto() }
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
        let index = TVSlideshow.clampedIndex(selectedIndex, in: vm.photos)
        // Keep the previous photo on screen until the next one arrives.
        if let loaded = try? await vm.fullImage(for: vm.photos[index]) {
            image = loaded
        }
    }
}

// MARK: - Now Playing Detail

struct TVNowPlayingDetailView: View {
    let track: NowPlayingTrack?
    let isConnected: Bool
    let error: PanelError?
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
                ContentUnavailableView(
                    TVNowPlayingPanel.statusText(isConnected: isConnected, error: error),
                    systemImage: "music.note.slash"
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
