import SwiftUI

// MARK: - LocationPanelView (T037)

struct LocationPanelView: View {
    @State var viewModel: LocationViewModel
    @Environment(\.panelDensity) private var density

    /// Members shown on a dashboard card; the detail screen shows everyone.
    private static let compactLimit = 3

    var body: some View {
        PanelView(title: "Family", icon: Icon.location, tint: AppSection.location.tint) {
            content
        }
        .task { await viewModel.run() }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            skeleton
        } else if let error = viewModel.error {
            ErrorStateView(error: error) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.members.isEmpty {
            permissionPrompt
        } else {
            memberList
        }
    }

    // MARK: - Member list

    /// A plain stack, not a scroll view: the card sits inside the dashboard's scroll view, and the detail
    /// screens scroll as a whole. A card shows a few members and a "+N more" line.
    private var memberList: some View {
        let list = LocationViewModel.capped(viewModel.members, to: density == .expanded ? nil : Self.compactLimit)
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(list.shown) { member in
                MemberRow(member: member)
                    .locationCardContextMenu(
                        memberName: member.displayName,
                        coordinate: member.location?.coordinate
                    )
            }
            if list.hidden > 0 {
                Text("+\(list.hidden) more")
                    .font(.caption)
                    .foregroundStyle(Color.secondaryLabel)
                    .numericTransition(value: list.hidden)
                    .accessibilityLabel("\(list.hidden) more family members")
            }
        }
    }

    /// The loading state is the real rows, built from stand-in members, so nothing shifts when data arrives.
    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(FamilyMember.placeholders(count: Self.compactLimit)) { MemberRow(member: $0) }
        }
        .skeleton(panelName: "Family")
    }

    // MARK: - Permission prompt (no members available)

    private var permissionPrompt: some View {
        EmptyStateView(
            "No Locations Yet",
            systemImage: Icon.locationUnavailable,
            message: Self.emptyMessage(reportsOwnLocation: LocationService.deviceReportsLocation)
        )
        .accessibilityElement(children: .combine)
    }

    /// Only an iPhone shares its location, so other devices point to it rather than to their own settings.
    static func emptyMessage(reportsOwnLocation: Bool) -> String {
        if reportsOwnLocation {
            return "Shows devices signed in to your Apple ID. Allow Sonas to use your location in the system "
                + "Settings app, under Privacy & Security."
        }
        return "Shows the location your iPhone shares from Sonas. Open Sonas on your iPhone and allow it to use "
            + "your location."
    }
}

// MARK: - MemberRow

private struct MemberRow: View {
    let member: FamilyMember

    var body: some View {
        // Staleness comes from the clock, so redraw each minute even when no new location arrives.
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            HStack(spacing: 12) {
                MemberAvatar(id: member.id, name: member.displayName, isStale: member.isStale)

                VStack(alignment: .leading, spacing: 2) {
                    Text(member.displayName)
                        .font(.body)
                        .foregroundStyle(Color.panelForeground)

                    Text(member.location?.ageLabel ?? "Location unavailable")
                        .font(.caption)
                        .foregroundStyle(member.isStale ? Color.secondaryLabel : Color.panelForeground)
                }

                Spacer()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(member.displayName): \(member.location?.ageLabel ?? "Location unavailable")")
        }
    }
}
