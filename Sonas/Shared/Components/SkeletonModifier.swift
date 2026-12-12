import SwiftUI

// MARK: - Skeleton

extension View {
    /// Draws a panel's real layout as a loading placeholder: text becomes bars (`.redacted`), the content cannot be
    /// tapped, VoiceOver reads one "loading" label, and a soft highlight sweeps across it. With Reduce Motion on, the
    /// highlight holds still.
    func skeleton(panelName: String) -> some View {
        modifier(SkeletonModifier(panelName: panelName))
    }
}

private struct SkeletonModifier: ViewModifier {
    let panelName: String

    @State private var phase: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .redacted(reason: .placeholder)
            .mask { shimmerMask }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLoading(panelName)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }

    /// A bright band over a dimmer base; the band's centre moves from before the leading edge to past the trailing one.
    private var shimmerMask: some View {
        let centre = -0.3 + phase * 1.6
        return LinearGradient(
            stops: [
                .init(color: .black.opacity(0.45), location: max(0, centre - 0.3)),
                .init(color: .black, location: min(1, max(0, centre))),
                .init(color: .black.opacity(0.45), location: min(1, centre + 0.3))
            ],
            startPoint: .leading,
            endPoint: .trailing,
        )
    }
}
