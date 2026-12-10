import SwiftUI

// MARK: - EventsPanelView (T039)

struct EventsPanelView: View {
    @State var viewModel: EventsViewModel
    @Environment(\.panelDensity) private var density

    var body: some View {
        PanelView(title: "Calendar", icon: Icon.calendar, tint: AppSection.calendar.tint) {
            content
        }
        .task { await viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            LoadingStateView(rows: 3)
        } else if let error = viewModel.error {
            ErrorStateView(error: error) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.needsGoogleReconnect {
            googleReconnectPrompt
        } else if viewModel.events.isEmpty {
            emptyState
        } else {
            eventList
        }
    }

    // MARK: - Event list (max 3 on the dashboard card; everything when expanded)

    private var eventList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(density == .expanded ? viewModel.events : Array(viewModel.events.prefix(3))) { event in
                EventRow(event: event)
                    .eventRowContextMenu(event: event)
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
            Button("Reconnect Google") {
                Task { await viewModel.reconnectGoogle() }
            }
            .font(.buttonLabel)
            .sonasProminentButton()
            .accessibilityInfo("Reconnect Google Calendar", hint: "Re-authorise Google Calendar access")
        }
    }
}

// MARK: - EventRow

private struct EventRow: View {
    let event: CalendarEvent

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            // Calendar colour dot
            Circle()
                .fill(event.calendarColorHex.map { Color(hex: $0) } ?? Color.accent)
                .frame(width: 8, height: 8)
                .padding(.top, 4)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.body)
                    .foregroundStyle(Color.panelForeground)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(event.formattedDateRange)
                        .font(.caption)
                        .foregroundStyle(Color.secondaryLabel)

                    if !event.attendees.isEmpty {
                        Text("· \(event.attendees.prefix(2).joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(Color.secondaryLabel)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()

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
        .accessibilityLabel("\(event.title), \(event.formattedDateRange)")
    }
}
