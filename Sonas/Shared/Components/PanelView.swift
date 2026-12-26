import SwiftUI

// MARK: - Panel environment

extension EnvironmentValues {
    /// Optional trailing control shown in every `PanelView` header below this point in the tree
    /// (e.g. the iPhone dashboard's "show all" chevron). Set on a single panel, not a container.
    @Entry var panelAccessory: AnyView?

    /// A link drawn behind every `PanelView` below this point, so a tap anywhere on the card that
    /// is not a control inside it follows the link (the iPhone dashboard's whole-card navigation).
    /// Set on a single panel, not a container.
    @Entry var panelCardLink: AnyView?
}

// MARK: - PanelView

/// Base chrome wrapper for all Sonas dashboard panels.
/// Provides: title bar, stale-data badge and last-updated label, on the standard card surface.
/// Usage: Wrap a panel's content in `PanelView(title:icon:tint:) { ... }`.
///
/// The header is deliberately quiet (section-tinted icon, `.panelTitle`, no divider) so the
/// content, not the label, is what the eye lands on.
struct PanelView<Content: View>: View {
    let title: String
    let icon: String
    /// Identity colour of the header icon; pass the section's `AppSection.tint`.
    let tint: Color
    let lastUpdated: Date?
    @ViewBuilder let content: () -> Content
    @Environment(\.panelAccessory) private var accessory
    @Environment(\.panelCardLink) private var panelCardLink
    @Environment(\.panelResizeKey) private var resizeKey
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        title: String,
        icon: String,
        tint: Color = .accent,
        lastUpdated: Date? = nil,
        @ViewBuilder content: @escaping () -> Content,
    ) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.lastUpdated = lastUpdated
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            panelHeader
            content()
                .padding(.horizontal, Layout.panelPadding)
                .padding(.top, Layout.spacingXS)
                .padding(.bottom, Layout.panelPadding)
        }
        .panelResizable(key: resizeKey)
        .background { cardLink }
        .sonasCard()
        // No hover effect: most panels are not themselves tappable, and a pointer highlight on a
        // whole card promised an interaction that did not exist.
        .accessibilityPanel(label: title)
    }

    /// Behind the content, inside the card, so controls on the card keep their own taps and the
    /// card surface does not cover the link.
    @ViewBuilder
    private var cardLink: some View {
        if let cardLink = panelCardLink {
            cardLink
        }
    }

    /// At accessibility text sizes the timestamp gets its own line; beside the title it squeezed
    /// the title until it broke mid-word ("Tas / ks").
    private var stacksTimestamp: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    private var panelHeader: some View {
        VStack(alignment: .leading, spacing: Layout.spacingXS) {
            HStack(spacing: Layout.spacingS) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.panelTitle)
                    .foregroundStyle(Color.panelForeground)
                    .layoutPriority(1)

                Spacer()

                if !stacksTimestamp {
                    timestamp
                }

                if let accessory {
                    accessory
                }
            }

            if stacksTimestamp {
                timestamp
            }
        }
        .padding(.horizontal, Layout.panelPadding)
        .padding(.vertical, Layout.spacingM)
    }

    @ViewBuilder
    private var timestamp: some View {
        if let lastUpdated {
            // A formatted relative date is worked out once per render, and a card redraws only when its view model
            // changes; the timeline keeps "5 min ago" (and its VoiceOver label) true in between.
            TimelineView(.everyMinute) { _ in
                Text(lastUpdated, format: .relative(presentation: .named))
                    .font(.timestamp)
                    .foregroundStyle(Color.secondaryLabel)
                    .accessibilityLabel("Last updated \(lastUpdated.formatted(.relative(presentation: .named)))")
            }
        }
    }
}

// MARK: - PanelError

/// Human-readable error type surfaced in panel error states.
struct PanelError: Error, Equatable {
    let title: String
    let message: String
    let isRetryable: Bool
    /// True when the fix is in Sonas's own Settings, so the error shows an "Open Settings" button.
    var offersSettings = false

    static let networkUnavailable = PanelError(
        title: "No Connection",
        message: "Check your network connection and try again.",
        isRetryable: true,
    )

    static let permissionDenied = PanelError(
        title: "Permission Required",
        message: "Enable access in Settings to use this feature.",
        isRetryable: false,
    )

    static let notConfigured = PanelError(
        title: "No Home Location",
        message: "Choose Set Home Location in Settings to see the weather.",
        isRetryable: false,
        offersSettings: true,
    )
}

// MARK: - Stale badge overlay modifier

extension View {
    /// Overlays an offline "Updated X ago" capsule with a retry button, but only while `isStale`.
    ///
    /// Callers previously applied this unconditionally, so every fresh Weather and Tasks card
    /// carried an offline badge. Pass the view model's "live fetch failed, showing cache" flag.
    /// - Parameters:
    ///   - isStale: True when the panel is showing cached data because the live fetch failed.
    ///   - lastUpdated: When the cached data was fetched; nil shows "Offline" with no age.
    ///   - onRetry: Called by the badge's retry button.
    func staleDataBadge(isStale: Bool, lastUpdated: Date?, onRetry: @escaping () -> Void) -> some View {
        overlay(alignment: .bottomTrailing) {
            if isStale {
                StaleDataBadge(lastUpdated: lastUpdated, onRetry: onRetry)
                    .padding(Layout.spacingS)
                    .transition(.opacity)
            }
        }
    }
}

private struct StaleDataBadge: View {
    let lastUpdated: Date?
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: Icon.offline)
                .foregroundStyle(Color.errorRed)
                .symbolBounceOnAppear()
                .accessibilityHidden(true)
            Group {
                if let lastUpdated {
                    // Offline, nothing else redraws the card, so the age would stop at its last render.
                    TimelineView(.everyMinute) { _ in
                        Text("Updated \(lastUpdated, format: .relative(presentation: .named))")
                    }
                } else {
                    Text("Offline")
                }
            }
            .foregroundStyle(Color.panelForeground)
            Button(action: onRetry) {
                Image(systemName: Icon.refresh)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Color.accent)
            .accessibilityInfo("Retry", hint: "Refresh this panel")
        }
        .font(.timestamp.weight(.medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .sonasGlassCapsule()
        .accessibilityElement(children: .contain)
    }
}
