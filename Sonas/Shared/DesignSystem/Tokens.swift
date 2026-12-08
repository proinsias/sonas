import SwiftUI

// MARK: - Layout tokens

/// Spacing, radius and sizing constants shared by every platform.
///
/// tvOS uses larger values: content is read from ~3 m away, focus effects need room to
/// scale without clipping, and the TV safe area is far wider than a phone's.
enum Layout {
    // MARK: Spacing

    #if os(tvOS)
        static let spacingXS: CGFloat = 8
        static let spacingS: CGFloat = 16
        static let spacingM: CGFloat = 24
        static let spacingL: CGFloat = 40
        static let panelPadding: CGFloat = 32
        static let panelCornerRadius: CGFloat = 28
        /// Gap between tiles in the TV grid; large enough that a focused (scaled) card never overlaps its neighbour.
        static let gridSpacing: CGFloat = 40
        /// Apple's TV safe area: 90 pt top/bottom, 60 pt leading/trailing.
        static let screenInsets = EdgeInsets(top: 60, leading: 80, bottom: 60, trailing: 80)
    #else
        static let spacingXS: CGFloat = 4
        static let spacingS: CGFloat = 8
        static let spacingM: CGFloat = 12
        static let spacingL: CGFloat = 16
        static let panelPadding: CGFloat = 16
        static let panelCornerRadius: CGFloat = 16
        static let gridSpacing: CGFloat = 24
        static let screenInsets = EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
    #endif

    // MARK: Panel content height

    /// Base content height for fixed-height panels (Weather, Tasks, Photos). Scaled with
    /// Dynamic Type via `PanelContentHeight` so large text is not clipped.
    #if os(tvOS)
        static let panelContentHeight: CGFloat = 280
    #else
        static let panelContentHeight: CGFloat = 200
    #endif
}

// MARK: - Dynamic-Type-aware panel height

/// Gives panel content a height that grows with Dynamic Type instead of a hard 200 pt clip.
private struct PanelContentHeight: ViewModifier {
    @ScaledMetric(relativeTo: .body) private var height = Layout.panelContentHeight

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .clipped()
    }
}

extension View {
    /// Standard fixed-height content area for a panel. Replaces the literal
    /// `.frame(minHeight: 200, maxHeight: 200)` previously copied into each panel.
    func panelContentFrame() -> some View {
        modifier(PanelContentHeight())
    }
}
