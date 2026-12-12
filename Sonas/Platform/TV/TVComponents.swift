import SwiftUI

// MARK: - TVCardButtonStyle

/// Focus treatment for tvOS tiles: an amber ring, a modest lift and a deeper shadow.
///
/// Replaces `.buttonStyle(.card)`, whose pale system highlight fought the navy panels. The style
/// is cross-platform (the TV views are also compiled into the iOS target), so it uses only
/// the `isFocused` environment value, which is simply always false off tvOS.
struct TVCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVCardBody(configuration: configuration)
    }
}

private struct TVCardBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Layout.panelCornerRadius)
        configuration.label
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.accent, lineWidth: isFocused ? 6 : 0))
            .scaleEffect(isFocused ? 1.03 : (configuration.isPressed ? 0.98 : 1))
            .shadow(
                color: .black.opacity(isFocused ? 0.45 : 0.15),
                radius: isFocused ? 28 : 8,
                x: 0,
                y: isFocused ? 14 : 4
            )
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

// MARK: - TVChipButtonStyle

/// Small pill button (appearance / unit toggles).
struct TVChipButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVChipBody(configuration: configuration)
    }
}

extension View {
    /// The theme and unit chips: the system glass button on tvOS 26, `TVChipButtonStyle` before that.
    @ViewBuilder
    func tvChipButtons() -> some View {
        if #available(iOS 26, tvOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(TVChipButtonStyle())
        }
    }
}

private struct TVChipBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .font(.callout.weight(.medium))
            .foregroundStyle(isFocused ? Color.onStatusFill : Color.panelForeground)
            .padding(.horizontal, Layout.spacingM)
            .padding(.vertical, Layout.spacingS)
            .background(isFocused ? Color.accent : Color.panelBackground, in: Capsule())
            .scaleEffect(isFocused ? 1.06 : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

// MARK: - TVRowButtonStyle

/// Focus treatment for rows inside a detail list (e.g. tapping a task to complete it).
struct TVRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TVRowBody(configuration: configuration)
    }
}

private struct TVRowBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isFocused) private var isFocused

    var body: some View {
        configuration.label
            .padding(.horizontal, Layout.spacingL)
            .padding(.vertical, Layout.spacingM)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Layout.panelCornerRadius / 2)
                    .fill(isFocused ? Color.accent.opacity(0.25) : Color.panelBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Layout.panelCornerRadius / 2)
                    .strokeBorder(Color.accent, lineWidth: isFocused ? 4 : 0)
            )
            .scaleEffect(isFocused ? 1.02 : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

// MARK: - tvFocusableRow

/// A scroll view on Apple TV scrolls only while something in it can take focus, so a list of
/// read-only rows (Calendar, Family) can't be scrolled with the remote. This makes each row
/// focusable and gives it the same focus ring as `TVRowButtonStyle`.
private struct TVFocusableRow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .modifier(TVFocusRing())
            .focusable()
    }
}

/// Reads `isFocused`, which only a descendant of the focusable view can see.
private struct TVFocusRing: ViewModifier {
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: Layout.panelCornerRadius / 2)
                    .strokeBorder(Color.accent, lineWidth: isFocused ? 4 : 0)
            )
            .scaleEffect(isFocused ? 1.02 : 1)
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

extension View {
    func tvFocusableRow() -> some View {
        modifier(TVFocusableRow())
    }
}

// MARK: - TVTile

/// Panel chrome for TV tiles: icon + title header and padded content on the panel surface.
/// Unlike `PanelView` it never shows an overlay badge (a nested button inside a focusable tile
/// can never receive focus), and its content fills the tile.
struct TVTile<Content: View>: View {
    let title: String
    let icon: String
    /// Identity colour for the header icon (`AppSection.tint`).
    var tint: Color = .accent
    var staleSince: Date?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.spacingM) {
            HStack(spacing: Layout.spacingS) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.panelTitle)
                    .foregroundStyle(Color.panelForeground)
                Spacer()
                if let staleSince {
                    Label {
                        Text(staleSince, format: .relative(presentation: .named))
                    } icon: {
                        Image(systemName: Icon.offline)
                    }
                    .font(.timestamp)
                    .foregroundStyle(Color.errorRed)
                    .accessibilityLabel(
                        "Offline, last updated \(staleSince.formatted(.relative(presentation: .named)))"
                    )
                }
            }
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(Layout.panelPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.panelBackground)
    }
}

// MARK: - Placeholder

/// Quiet empty / info message inside a tile.
struct TVPlaceholder: View {
    let icon: String
    let message: String

    var body: some View {
        VStack(spacing: Layout.spacingS) {
            Image(systemName: icon)
                .font(.placeholderSymbol)
                .foregroundStyle(Color.secondaryLabel)
                .accessibilityHidden(true)
            Text(message)
                .font(.callout)
                .foregroundStyle(Color.secondaryLabel)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
