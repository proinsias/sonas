import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

// MARK: - BurnInProtection

/// Keeps a display that is never allowed to sleep safe from burn-in, for Apple TV and an
/// always-on iPad:
///
/// 1. Disables the idle timer (and so the system screensaver / auto-lock) while `enabled`.
/// 2. Shifts the content a few points once a minute so static edges never sit on the same pixels.
/// 3. After `schedule.idleInterval` without input, covers the screen with `AmbientView` for
///    `schedule.duration`. Any tap / remote press dismisses it and restarts the idle clock.
///
/// "Input" is touch (a zero-distance simultaneous drag), tvOS move commands, and any change to the
/// `activity` token the caller supplies (e.g. the focused tile on tvOS).
private struct BurnInProtection: ViewModifier {
    let photoVM: PhotoViewModel
    let enabled: Bool
    let activity: AnyHashable
    let schedule: BurnInSchedule

    @State private var lastActivity = Date.now
    @State private var ambientStartedAt: Date?
    @State private var pixelShift = CGSize.zero

    private var isAmbient: Bool {
        enabled && ambientStartedAt != nil
    }

    func body(content: Content) -> some View {
        ZStack {
            // Backdrop so the few points exposed by the pixel shift aren't the window's default colour.
            Color.dashboardBackground.ignoresSafeArea()

            content
                .offset(enabled ? pixelShift : .zero)
                .animation(.easeInOut(duration: 2), value: pixelShift)
                // Unfocusable / untouchable while the ambient layer is up.
                .disabled(isAmbient)

            if isAmbient {
                AmbientView(photoVM: photoVM) { endAmbient() }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.8), value: isAmbient)
        .onChange(of: activity) { _, _ in noteActivity() }
        #if os(tvOS)
            .onMoveCommand { _ in noteActivity() }
        #else
            // Touch / pointer input resets the idle clock without interfering with the content's own
            // gestures. (DragGesture is unavailable on tvOS.) `.subviews` switches it off when disabled.
            .simultaneousGesture(
                DragGesture(minimumDistance: 0).onChanged { _ in noteActivity() },
                including: enabled ? .all : .subviews
            )
        #endif
            .task(id: enabled) { await runLoop() }
            .onAppear { setScreensaverDisabled(enabled) }
            .onChange(of: enabled) { _, newValue in setScreensaverDisabled(newValue) }
            .onDisappear { setScreensaverDisabled(false) }
    }

    private func noteActivity() {
        lastActivity = .now
    }

    private func endAmbient() {
        ambientStartedAt = nil
        lastActivity = .now
    }

    /// Checks every few seconds whether to start/end the ambient animation and rotates the shift.
    private func runLoop() async {
        guard enabled else {
            ambientStartedAt = nil
            pixelShift = .zero
            return
        }
        lastActivity = .now
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(5))
            let now = Date.now
            if let started = ambientStartedAt {
                if schedule.shouldEnd(now: now, startedAt: started) { endAmbient() }
            } else if schedule.shouldStart(now: now, lastActivity: lastActivity) {
                ambientStartedAt = now
            }
            pixelShift = schedule.pixelShift(minuteIndex: Int(now.timeIntervalSinceReferenceDate / 60))
        }
    }

    /// (The device can still sleep per its own Sleep After / Auto-Lock setting if that is shorter
    /// than the idle timer allows, e.g. on tvOS Settings > General > Sleep After.)
    private func setScreensaverDisabled(_ disabled: Bool) {
        #if os(tvOS) || os(iOS)
            UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }
}

extension View {
    /// Adds burn-in protection (see `BurnInProtection`).
    /// - Parameters:
    ///   - photoVM: Source of photos for the ambient animation.
    ///   - enabled: Turn the whole mechanism on or off (e.g. the iPad "Always-on display" setting).
    ///   - activity: Any hashable that changes whenever the user does something (resets the idle clock).
    func burnInProtected(
        photoVM: PhotoViewModel,
        enabled: Bool = true,
        activity: AnyHashable = 0,
        schedule: BurnInSchedule = .standard
    ) -> some View {
        modifier(BurnInProtection(photoVM: photoVM, enabled: enabled, activity: activity, schedule: schedule))
    }
}
