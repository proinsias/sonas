import SwiftUI

// MARK: - DashboardColumnsLayout

/// Places the iPad and Mac dashboard cards in the columns `DashboardGridPlan` picks for the width it is offered.
///
/// The cards are one flat `ForEach`, each tagged with `dashboardPanel(_:)`, so a card keeps its identity when the
/// width crosses a breakpoint and it moves to another column. With a `VStack` per column, a card that moved column
/// was a new view: its `.task` restarted (Calendar and Now Playing fetched again at once) and its per-view state,
/// such as a drag in progress, reset. Reading the width here also replaces the guessed first width, which laid out
/// two columns on a wide screen and then rebuilt them as three.
///
/// `SwiftUI.Layout` because the app's own `Layout` enum holds the spacing tokens.
struct DashboardColumnsLayout: SwiftUI.Layout {
    /// Gap between columns and between the cards in a column.
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = usableWidth(proposal.width, subviews: subviews)
        let height = frames(forWidth: width, subviews: subviews).values.map(\.maxY).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let slots = frames(forWidth: bounds.width, subviews: subviews)
        for subview in subviews {
            // Every card is tagged; anything else gets no room rather than a guessed slot.
            guard let panel = subview[DashboardPanelKey.self], let frame = slots[panel] else {
                subview.place(at: bounds.origin, anchor: .topLeading, proposal: .zero)
                continue
            }
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }

    /// The offered width, or, when none is offered (an ideal-size query), the widest card's own width.
    private func usableWidth(_ proposed: CGFloat?, subviews: Subviews) -> CGFloat {
        if let proposed, proposed.isFinite { return proposed }
        return subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    }

    /// Measures each card at its column's width, then asks the plan where it goes.
    private func frames(forWidth width: CGFloat, subviews: Subviews) -> [DashboardPanel: CGRect] {
        let cardWidth = DashboardGridPlan.columnWidth(forWidth: width, spacing: spacing)
        var heights: [DashboardPanel: CGFloat] = [:]
        for subview in subviews {
            guard let panel = subview[DashboardPanelKey.self] else { continue }
            heights[panel] = subview.sizeThatFits(ProposedViewSize(width: cardWidth, height: nil)).height
        }
        return DashboardGridPlan.frames(forWidth: width, spacing: spacing, heights: heights)
    }
}

// MARK: - Panel tag

private struct DashboardPanelKey: LayoutValueKey {
    static let defaultValue: DashboardPanel? = nil
}

extension View {
    /// Tags a dashboard card with its panel, so `DashboardColumnsLayout` knows which column and row it goes in.
    func dashboardPanel(_ panel: DashboardPanel) -> some View {
        layoutValue(key: DashboardPanelKey.self, value: panel)
    }
}
