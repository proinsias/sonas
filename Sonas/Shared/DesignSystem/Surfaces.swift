import SwiftUI

// MARK: - Card surface

/// The one card treatment for every panel-like surface (dashboard panels, the iPhone hero).
///
/// Elevation differs by appearance because drop shadows are invisible on a dark canvas:
/// - Light: white card, soft diffuse shadow.
/// - Dark: slightly lighter navy card with a 1 pt hairline border, no shadow.
///
/// Corners are `.continuous` (Apple's squircle), matching system cards and widgets.
/// Not used on tvOS tiles: `TVCardButtonStyle` owns their shape, scale and shadow for focus.
private struct SonasCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Layout.panelCornerRadius, style: .continuous)
        let isDark = scheme == .dark
        content
            .background(Color.panelBackground, in: shape)
            .clipShape(shape)
            .overlay {
                if isDark {
                    shape.strokeBorder(Color.divider, lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(isDark ? 0 : 0.07), radius: 14, x: 0, y: 4)
    }
}

extension View {
    /// Draws this view on the standard Sonas card surface (see `SonasCard`).
    func sonasCard() -> some View {
        modifier(SonasCard())
    }
}

// MARK: - Floating glass

extension View {
    /// A capsule for controls and notices that float over content (badges, toasts, captions). Liquid Glass on
    /// OS 26 and later, a material before that, so call sites carry no availability checks.
    /// Glass is for this layer only, never for content cards.
    @ViewBuilder
    func sonasGlassCapsule() -> some View {
        if #available(iOS 26, macOS 26, tvOS 26, watchOS 26, *) {
            glassEffect(.regular, in: .capsule)
        } else {
            background(.regularMaterial, in: Capsule())
        }
    }
}

// MARK: - Buttons

extension View {
    /// Primary call to action ("Connect", "Start Jam", "Try Again"): a filled amber capsule.
    ///
    /// The label uses `onStatusFill`, not the system's white: white on the dark theme's light
    /// amber is ~1.9:1, while `onStatusFill` on `accent` is asserted >= 4.5:1 in both themes
    /// by `DesignSystemTests`.
    func sonasProminentButton() -> some View {
        buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(Color.accent)
            .foregroundStyle(Color.onStatusFill)
    }

    /// Secondary action: tinted text on a translucent capsule of the same tint.
    /// Pass `Color.errorRed` for destructive actions such as "End Jam".
    func sonasSecondaryButton(tint: Color = .accent) -> some View {
        buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(tint)
    }
}
