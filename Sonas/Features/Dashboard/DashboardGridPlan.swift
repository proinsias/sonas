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
    // The breakpoints are for the cards' own width, inside the dashboard's 16 pt padding. They used to be
    // measured on the detail column outside it, at 700 and 1100, so these keep the same switch points.

    /// Below this the dashboard is one column (a narrow Slide Over or a small Mac window).
    static let twoColumnMinWidth: CGFloat = 668
    /// From this the dashboard has three columns (a wide Mac window, or iPad with the sidebar hidden).
    static let threeColumnMinWidth: CGFloat = 1068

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

    /// Width of each column at `width`, with `spacing` between the columns.
    static func columnWidth(forWidth width: CGFloat, spacing: CGFloat) -> CGFloat {
        let count = CGFloat(columnCount(forWidth: width))
        return max(0, (width - spacing * (count - 1)) / count)
    }

    /// Each card's frame at `width`, from its height at `columnWidth(forWidth:spacing:)`. Each column stacks its
    /// cards top to bottom in plan order with `spacing` between them; a card missing from `heights` gets no frame.
    static func frames(
        forWidth width: CGFloat,
        spacing: CGFloat,
        heights: [DashboardPanel: CGFloat]
    ) -> [DashboardPanel: CGRect] {
        let cardWidth = columnWidth(forWidth: width, spacing: spacing)
        var frames: [DashboardPanel: CGRect] = [:]
        for (index, column) in columns(forWidth: width).enumerated() {
            let x = CGFloat(index) * (cardWidth + spacing)
            var y: CGFloat = 0
            for panel in column {
                guard let height = heights[panel] else { continue }
                frames[panel] = CGRect(x: x, y: y, width: cardWidth, height: height)
                y += height + spacing
            }
        }
        return frames
    }
}
