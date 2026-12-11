import SwiftUI

// MARK: - BurnInSchedule

/// Timing and motion rules for burn-in protection on a display that is never allowed to sleep
/// (Apple TV, or a wall-mounted iPad with "Always-on display" enabled).
///
/// Pure value logic (no SwiftUI state) so it is unit-testable.
struct BurnInSchedule: Equatable {
    /// Seconds without remote input before the ambient animation starts.
    var idleInterval: TimeInterval = 10 * 60
    /// How long the ambient animation runs before returning to the dashboard.
    var duration: TimeInterval = 90
    /// Maximum home-screen pixel shift, in points, applied once a minute.
    var maxShift: CGFloat = 6

    static let standard = Self()

    /// True when the dashboard has been idle long enough to start the ambient animation.
    func shouldStart(now: Date, lastActivity: Date) -> Bool {
        now.timeIntervalSince(lastActivity) >= idleInterval
    }

    /// True when the ambient animation has run its course.
    func shouldEnd(now: Date, startedAt: Date) -> Bool {
        now.timeIntervalSince(startedAt) >= duration
    }

    /// Slowly rotating offset for the dashboard so static edges (tile borders, text) never sit on
    /// exactly the same pixels. `minuteIndex` is e.g. minutes since reference date.
    func pixelShift(minuteIndex: Int) -> CGSize {
        // Eight compass points at `maxShift`, cycling.
        let steps: [(CGFloat, CGFloat)] = [
            (0, 0), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1)
        ]
        let step = steps[((minuteIndex % steps.count) + steps.count) % steps.count]
        return CGSize(width: step.0 * maxShift, height: step.1 * maxShift)
    }
}

// MARK: - AmbientMotion

/// Smooth, never-repeating-for-long drift of a rectangle inside a container (a Lissajous path),
/// used to move the ambient clock across the whole screen.
enum AmbientMotion {
    /// Top-left origin for `content` inside `container` at `time` (seconds). Always fully
    /// on-screen: 0 <= x <= container.width - content.width, likewise for y.
    static func origin(at time: TimeInterval, container: CGSize, content: CGSize) -> CGPoint {
        let freeX = max(0, container.width - content.width)
        let freeY = max(0, container.height - content.height)
        // Different, incommensurate periods (in seconds) on each axis.
        let px = 0.5 + 0.5 * sin(2 * .pi * time / 47)
        let py = 0.5 + 0.5 * sin(2 * .pi * time / 31 + 1.3)
        return CGPoint(x: freeX * px, y: freeY * py)
    }
}

// MARK: - AmbientView

/// Full-screen burn-in protection: a slowly zooming family photo (if any) under a clock that
/// drifts across the whole screen. Every pixel changes continuously. Any remote press dismisses it.
///
/// Uses fixed black/white rather than the palette so it is identical (and dim) in both themes.
struct AmbientView: View {
    let photoVM: PhotoViewModel
    let onDismiss: () -> Void

    @State private var photoData: Data?
    @State private var photoIndex = 0
    @State private var startedAt = Date()
    @FocusState private var isFocused: Bool

    private static let photoInterval: TimeInterval = 15
    private static let clockSize = CGSize(width: 520, height: 220)

    var body: some View {
        Button(action: onDismiss) {
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    Color.black
                    photoLayer(size: proxy.size)
                    clockLayer(container: proxy.size)
                }
            }
            .ignoresSafeArea()
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .onAppear {
            startedAt = Date()
            isFocused = true
        }
        .task(id: photoIndex) { await loadPhoto() }
        .onReceive(Timer.publish(every: Self.photoInterval, on: .main, in: .common).autoconnect()) { _ in
            guard !photoVM.photos.isEmpty else { return }
            photoIndex = (photoIndex + 1) % photoVM.photos.count
        }
        #if os(tvOS)
        .onMoveCommand { _ in onDismiss() }
        .onExitCommand { onDismiss() }
        .onPlayPauseCommand { onDismiss() }
        #endif
        .accessibilityLabel("Screen saver. Tap or press any button to return to Sonas.")
    }

    @ViewBuilder
    private func photoLayer(size: CGSize) -> some View {
        if let data = photoData, let image = PlatformImage(data: data) {
            TimelineView(.animation) { context in
                // Slow zoom that restarts with each photo (Ken Burns), kept dim.
                let progress = context.date.timeIntervalSince(startedAt)
                    .truncatingRemainder(dividingBy: Self.photoInterval) / Self.photoInterval
                platformImage(image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .scaleEffect(1.0 + 0.08 * progress)
                    .clipped()
                    .opacity(0.45)
            }
        }
    }

    private func platformImage(_ image: PlatformImage) -> Image {
        #if os(macOS)
            Image(nsImage: image)
        #else
            Image(uiImage: image)
        #endif
    }

    private func clockLayer(container: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { context in
            let origin = AmbientMotion.origin(
                at: context.date.timeIntervalSince(startedAt),
                container: container,
                content: Self.clockSize
            )
            VStack(alignment: .leading, spacing: 4) {
                // The one deliberate exception to `Font.displayNumeral`: thin lights fewer pixels.
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: 120, weight: .thin, design: .rounded))
                    .monospacedDigit()
                Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.title3)
            }
            .foregroundStyle(Color.white.opacity(0.85))
            .shadow(color: .black.opacity(0.6), radius: 8)
            .frame(width: Self.clockSize.width, height: Self.clockSize.height, alignment: .leading)
            .offset(x: origin.x, y: origin.y)
        }
    }

    private func loadPhoto() async {
        guard !photoVM.photos.isEmpty else {
            photoData = nil
            return
        }
        let index = min(photoIndex, photoVM.photos.count - 1)
        // A failed load keeps the photo already on screen.
        if let data = try? await photoVM.loadFullImage(for: photoVM.photos[index]) {
            photoData = data
        }
    }
}
