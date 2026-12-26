#if !os(tvOS) && !os(watchOS)
    import EventKit
#endif
import SwiftUI

// MARK: - EventsPanelView (T039)

struct EventsPanelView: View {
    @State var viewModel: EventsViewModel
    @Environment(\.panelDensity) private var density

    var body: some View {
        PanelView(title: "Calendar", icon: Icon.calendar, tint: AppSection.calendar.tint) {
            content
        }
        .task { await viewModel.run() }
        #if !os(tvOS) && !os(watchOS)
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
                viewModel.calendarStoreDidChange()
            }
        #endif
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            skeleton
        } else if let error = viewModel.error {
            ErrorStateView(error: error) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.needsGoogleReconnect, viewModel.events.isEmpty {
            googleReconnectPrompt
        } else if viewModel.events.isEmpty {
            emptyState
        } else {
            VStack(alignment: .leading, spacing: 10) {
                // The device's own events still load while Google waits to be reconnected; the whole agenda used
                // to give way to the prompt until the user reconnected or disconnected.
                if viewModel.needsGoogleReconnect {
                    reconnectGoogleButton
                }
                eventList
                    .staleDataBadge(isStale: viewModel.liveDataFailed, lastUpdated: viewModel.lastUpdated) {
                        Task { await viewModel.refresh() }
                    }
            }
        }
    }

    // MARK: - Event list (3 lines on the dashboard card, headers included; everything when expanded)

    private static let compactRowBudget = 3

    private var eventList: some View {
        // Every minute, so "in 25 min" and "Now" stay true while the card is on screen.
        TimelineView(.everyMinute) { timeline in
            agenda(of: viewModel.events, now: timeline.date)
        }
    }

    /// The loading state is the real agenda, built from stand-in events, so nothing shifts when data arrives.
    private var skeleton: some View {
        let now = Date.now
        return agenda(of: CalendarEvent.placeholders(now: now), now: now)
            .skeleton(panelName: "Calendar")
    }

    private func agenda(of events: [CalendarEvent], now: Date) -> some View {
        let items = EventAgenda.items(
            for: events,
            now: now,
            rowBudget: density == .expanded ? nil : Self.compactRowBudget,
        )
        let next = EventAgenda.nextEvent(in: events, now: now)
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(items) { item in
                switch item {
                case let .header(_, title):
                    Text(title)
                        .font(.timestamp.weight(.semibold))
                        .foregroundStyle(Color.secondaryLabel)
                        .textCase(.uppercase)
                        .accessibilityAddTraits(.isHeader)
                case let .event(event):
                    let isNext = event.id == next?.id
                    EventRow(event: event, badge: isNext ? EventAgenda.badge(for: event, now: now) : nil)
                        .eventRowContextMenu(event: event)
                }
            }
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        EmptyStateView(
            "Nothing Scheduled",
            systemImage: "calendar.badge.checkmark",
            message: "The next 48 hours are clear."
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("No upcoming events")
    }

    // MARK: - Google reconnect prompt

    private var googleReconnectPrompt: some View {
        EmptyStateView(
            "Google Calendar Disconnected",
            systemImage: Icon.connect,
            message: "Sign in again to see your Google events."
        ) {
            reconnectGoogleButton
        }
    }

    private var reconnectGoogleButton: some View {
        Button("Reconnect Google") {
            Task { await viewModel.reconnectGoogle() }
        }
        .font(.buttonLabel)
        .sonasProminentButton()
        .accessibilityInfo("Reconnect Google Calendar", hint: "Re-authorise Google Calendar access")
    }
}

// MARK: - EventRow

private struct EventRow: View {
    let event: CalendarEvent
    /// "Now" or "in 25 min" on the next event, otherwise nil.
    let badge: String?

    /// Wide enough for "10:30 AM" and "All day"; grows with Dynamic Type so they never truncate.
    @ScaledMetric(relativeTo: .caption) private var timeColumnWidth: CGFloat = 68
    /// Set while a skeleton is drawn, when the calendar colour would be a made-up one.
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(event.formattedTime)
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Color.secondaryLabel)
                .frame(width: timeColumnWidth, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 2)

            // Calendar colour dot
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.body)
                    .foregroundStyle(Color.panelForeground)
                    .lineLimit(1)

                if !event.attendees.isEmpty {
                    Text(event.attendees.prefix(2).joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(Color.secondaryLabel)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if let badge {
                Text(badge)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accent)
            }

            // Source badge. `icloud`, not `applelogo`: Apple restricts use of its logo in apps.
            Image(systemName: event.source == .google ? "g.circle.fill" : "icloud")
                .font(.caption2)
                .foregroundStyle(Color.secondaryLabel)
                .accessibilityHidden(true)
        }
        // The gap between the title and the source icon is a Spacer, which is not hit-testable;
        // without this the context menu only opens when the press lands on the text or icon.
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var dotColor: Color {
        if !redactionReasons.isEmpty { return Color.secondaryLabel.opacity(0.25) }
        return event.calendarColorHex.map { Color(hex: $0) } ?? Color.accent
    }

    private var accessibilityText: String {
        let when = event.isAllDay ? "all day" : "at \(event.formattedTime)"
        return [event.title, when, badge].compactMap(\.self).joined(separator: ", ")
    }
}
