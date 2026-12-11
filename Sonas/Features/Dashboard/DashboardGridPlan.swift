import CoreGraphics

// MARK: - DashboardPanel

/// The cards on the iPad and Mac dashboard, below the hero.
enum DashboardPanel: CaseIterable, Equatable {
    case events
    case family
    case weather
    case photos
    case tasks
    case nowPlaying
}

// MARK: - DashboardGridPlan

/// Which cards go in which column at a given width. Cards have very different heights, so a grid
/// with equal rows leaves gaps; instead each column is its own stack and the plan pairs a tall card
/// with a short one. Pure, so the breakpoints and the pairing are testable.
enum DashboardGridPlan {
    /// Below this the dashboard is one column (a narrow Slide Over or a small Mac window).
    static let twoColumnMinWidth: CGFloat = 700
    /// From this the dashboard has three columns (a wide Mac window, or iPad with the sidebar hidden).
    static let threeColumnMinWidth: CGFloat = 1100

    static func columnCount(forWidth width: CGFloat) -> Int {
        if width >= threeColumnMinWidth { return 3 }
        if width >= twoColumnMinWidth { return 2 }
        return 1
    }

    /// Columns left to right, each top to bottom. Every panel appears exactly once.
    static func columns(forWidth width: CGFloat) -> [[DashboardPanel]] {
        switch columnCount(forWidth: width) {
        case 3:
            // Events and Photos are the large cards, Tasks the tall one; Weather, Family and Now
            // Playing fill the space under each.
            [[.events, .family], [.photos, .weather], [.tasks, .nowPlaying]]
        case 2:
            [[.events, .family, .tasks], [.weather, .photos, .nowPlaying]]
        default:
            [[.events, .family, .weather, .tasks, .photos, .nowPlaying]]
        }
    }
}
