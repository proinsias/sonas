import SwiftUI

// MARK: - EmptyStateView

/// The one empty / not-set-up / error message layout for panels: symbol, title, optional
/// message, optional actions.
///
/// Replaces the eight hand-rolled `VStack { Image; Text }` prompts that each used different
/// fonts and spacing.
/// - In an `.expanded` panel (iPad/Mac detail column, iPhone detail screen) it is Apple's
///   `ContentUnavailableView`, so it looks exactly like the system's own empty states.
/// - In a `.compact` dashboard card, where `ContentUnavailableView`'s large title and symbol
///   would overflow a ~200 pt card, it is a smaller layout with the same hierarchy.
///
/// Usage:
/// ```swift
/// EmptyStateView("Connect Spotify", systemImage: Icon.connect, message: "See what's playing on Spotify.") {
///     Button("Connect") { ... }.sonasProminentButton()
/// }
/// ```
struct EmptyStateView<Actions: View>: View {
    let title: String
    let systemImage: String
    let message: String?
    /// Colour of the symbol; `secondaryLabel` for neutral states, `errorRed` for errors.
    let symbolTint: Color
    @ViewBuilder let actions: () -> Actions

    @Environment(\.panelDensity) private var density

    init(
        _ title: String,
        systemImage: String,
        message: String? = nil,
        symbolTint: Color = .secondaryLabel,
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.title = title
        self.systemImage = systemImage
        self.message = message
        self.symbolTint = symbolTint
        self.actions = actions
    }

    var body: some View {
        switch density {
        case .expanded:
            ContentUnavailableView {
                Label {
                    Text(title).foregroundStyle(Color.panelForeground)
                } icon: {
                    Image(systemName: systemImage).foregroundStyle(symbolTint)
                }
            } description: {
                if let message {
                    Text(message).foregroundStyle(Color.secondaryLabel)
                }
            } actions: {
                actions()
            }
        case .compact:
            compactLayout
        }
    }

    private var compactLayout: some View {
        VStack(spacing: Layout.spacingS) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(symbolTint)
                .accessibilityHidden(true)

            VStack(spacing: Layout.spacingXS) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.panelForeground)
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryLabel)
                }
            }
            .multilineTextAlignment(.center)

            actions()
                .controlSize(.small)
                .padding(.top, Layout.spacingXS)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Layout.spacingL)
    }
}

extension EmptyStateView where Actions == EmptyView {
    /// An empty state with no actions.
    init(_ title: String, systemImage: String, message: String? = nil, symbolTint: Color = .secondaryLabel) {
        self.init(title, systemImage: systemImage, message: message, symbolTint: symbolTint) { EmptyView() }
    }
}
