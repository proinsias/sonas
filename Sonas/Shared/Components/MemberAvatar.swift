import SwiftUI

// MARK: - MemberAvatar

/// A person's monogram circle with a freshness badge, used wherever the family is listed.
/// Takes plain values so both `FamilyMember` and the watch's `WatchSnapshot.Member` can use it.
struct MemberAvatar: View {
    let id: String
    let name: String
    /// True when the last location is older than the stale threshold; shows a grey clock badge
    /// instead of the green dot, so the state is not carried by colour alone.
    let isStale: Bool

    @ScaledMetric private var size: CGFloat
    /// Set while a skeleton is drawn: a plain grey disc, without a colour, initials or badge.
    @Environment(\.redactionReasons) private var redactionReasons

    init(id: String, name: String, isStale: Bool, size: CGFloat = 36) {
        self.id = id
        self.name = name
        self.isStale = isStale
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        if redactionReasons.isEmpty {
            avatar
        } else {
            Circle().fill(Color.secondaryLabel.opacity(0.25)).frame(width: size, height: size)
        }
    }

    private var avatar: some View {
        Text(MemberAvatarStyle.initials(for: name))
            .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
            .foregroundStyle(Color(hex: Palette.onAvatar))
            .frame(width: size, height: size)
            .background(Color(hex: MemberAvatarStyle.fillHex(for: id)), in: Circle())
            // A hairline so the circle stands out on the dark card, where the fills are not far
            // from the surface.
            .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
            .overlay(alignment: .bottomTrailing) { freshnessBadge }
            .accessibilityHidden(true)
    }

    private var freshnessBadge: some View {
        let badge = size * 0.36
        return Circle()
            .fill(isStale ? Color.secondaryLabel : Color.successGreen)
            .frame(width: badge, height: badge)
            .overlay {
                if isStale {
                    Image(systemName: "clock.fill")
                        .font(.system(size: badge * 0.62))
                        .foregroundStyle(Color.panelBackground)
                }
            }
            // A ring in the card colour separates the badge from the avatar.
            .overlay(Circle().strokeBorder(Color.panelBackground, lineWidth: 1.5))
            .offset(x: badge * 0.15, y: badge * 0.15)
    }
}
