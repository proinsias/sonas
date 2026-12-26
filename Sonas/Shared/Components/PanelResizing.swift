import SwiftUI

// MARK: - Environment

extension EnvironmentValues {
    /// Set on a screen to let the user drag the bottom edge of every `PanelView` below it. The key names the
    /// screen and panel, so a size is remembered per place ("dashboard.tasks", "detail.tasks").
    /// Nil leaves the panel at its automatic height.
    @Entry var panelResizeKey: String?

    /// True while the card's height was set by dragging, so its content fills the card instead of keeping
    /// its fixed height. Read by `panelContentFrame`.
    @Entry var panelHasCustomHeight = false
}

extension View {
    /// Adds the bottom-edge drag handle when `panelResizeKey` is set. Apple TV and Apple Watch have no pointer or drag.
    @ViewBuilder
    func panelResizable(key: String?) -> some View {
        #if os(tvOS) || os(watchOS)
            self
        #else
            if let key { modifier(PanelResize(key: key)) } else { self }
        #endif
    }
}

#if !os(tvOS) && !os(watchOS)

    // MARK: - PanelResize

    /// Lets the user drag a card's bottom edge to set its height. The height is saved per `key`, a double-tap on
    /// the handle goes back to automatic, and VoiceOver can adjust it up and down or reset it with an action.
    private struct PanelResize: ViewModifier {
        static let minHeight: CGFloat = 160
        static let maxHeight: CGFloat = 1200
        /// How far one VoiceOver or keyboard adjustment moves the edge.
        static let adjustStep: CGFloat = 40
        private static let handleHeight: CGFloat = 16

        @AppStorage private var storedHeight: Double
        /// The card's height as laid out now, read before a drag starts.
        @State private var measuredHeight: CGFloat = 0
        @State private var dragStartHeight: CGFloat?
        @State private var liveHeight: CGFloat?
        @State private var isHovering = false

        init(key: String) {
            _storedHeight = AppStorage(wrappedValue: 0, "panelHeight.\(key)")
        }

        private var customHeight: CGFloat? {
            liveHeight ?? (storedHeight > 0 ? CGFloat(storedHeight) : nil)
        }

        func body(content: Content) -> some View {
            content
                .frame(height: customHeight)
                .clipped()
                .environment(\.panelHasCustomHeight, customHeight != nil)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measuredHeight = $0 }
                .overlay(alignment: .bottom) { handle }
        }

        private var handle: some View {
            Capsule()
                .fill(Color.secondaryLabel)
                .frame(width: 36, height: 4)
                .opacity(isHovering || liveHeight != nil ? 0.9 : 0.35)
                .frame(maxWidth: .infinity, minHeight: Self.handleHeight, maxHeight: Self.handleHeight)
                .contentShape(Rectangle())
                .gesture(drag)
                .onTapGesture(count: 2) { storedHeight = 0 }
                .onHover { hovering in
                    isHovering = hovering
                }
            #if os(macOS)
                // The system restores the cursor when the pointer leaves or the view goes away. A manual
                // push/pop left the resize cursor stuck when the card was removed mid-hover (a section switch).
                .pointerStyle(.rowResize)
            #endif
                .accessibilityElement()
                .accessibilityLabel("Panel height")
                // VoiceOver's double tap is one activation, which the two-tap reset gesture never receives,
                // so the reset is a named action instead, and each adjustment announces the new height.
                .accessibilityValue(customHeight.map { "\(Int($0)) points" } ?? "Automatic")
                .accessibilityHint("Swipe up or down to make this panel taller or shorter.")
                .accessibilityAction(named: "Reset to automatic height") { storedHeight = 0 }
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: adjust(by: Self.adjustStep)
                    case .decrement: adjust(by: -Self.adjustStep)
                    @unknown default: break
                    }
                }
        }

        private var drag: some Gesture {
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let start = dragStartHeight ?? measuredHeight
                    dragStartHeight = start
                    liveHeight = Self.clamped(start + value.translation.height)
                }
                .onEnded { _ in
                    if let liveHeight { storedHeight = Double(liveHeight) }
                    liveHeight = nil
                    dragStartHeight = nil
                }
        }

        private func adjust(by delta: CGFloat) {
            storedHeight = Double(Self.clamped((customHeight ?? measuredHeight) + delta))
        }

        static func clamped(_ height: CGFloat) -> CGFloat {
            min(max(height, minHeight), maxHeight)
        }
    }

#endif
