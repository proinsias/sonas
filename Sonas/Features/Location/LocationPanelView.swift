import SwiftUI

// MARK: - LocationPanelView (T037)

struct LocationPanelView: View {
    @State var viewModel: LocationViewModel

    var body: some View {
        PanelView(title: "Family", icon: Icon.location, tint: AppSection.location.tint) {
            content
        }
        .task { await viewModel.start() }
        .onDisappear { Task { await viewModel.stop() } }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            LoadingStateView(rows: 3)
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

    private var memberList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(viewModel.members) { member in
                    MemberRow(member: member)
                        .locationCardContextMenu(
                            memberName: member.displayName,
                            coordinate: member.location?.coordinate
                        )
                }
            }
        }
    }

    // MARK: - Permission prompt (no members available)

    private var permissionPrompt: some View {
        EmptyStateView(
            "No Locations Yet",
            systemImage: Icon.locationUnavailable,
            message: "Shows devices signed in to your Apple ID. Allow Sonas to use your location in the system "
                + "Settings app, under Privacy & Security."
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - MemberRow

private struct MemberRow: View {
    let member: FamilyMember

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(member.isStale ? Color.secondaryLabel : Color.successGreen)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)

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
