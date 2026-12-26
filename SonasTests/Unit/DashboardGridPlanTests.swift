import CoreGraphics
@testable import Sonas
import Testing

@Suite("DashboardGridPlan")
struct DashboardGridPlanTests {
    @Test(arguments: [
        (320, 1), (667, 1), (668, 2), (1067, 2), (1068, 3), (2560, 3)
    ] as [(CGFloat, Int)])
    func `column count follows the breakpoints`(width: CGFloat, expected: Int) {
        // The card width inside the 16 pt padding: 668 and 1068 are the old 700 and 1100 detail-column widths.
        #expect(DashboardGridPlan.columnCount(forWidth: width) == expected)
    }

    @Test(arguments: [500, 800, 1400] as [CGFloat])
    func `every panel appears once in every layout`(width: CGFloat) {
        let panels = DashboardGridPlan.columns(forWidth: width).flatMap(\.self)
        #expect(panels.count == DashboardPanel.allCases.count)
        #expect(Set(panels.map { "\($0)" }).count == DashboardPanel.allCases.count)
    }

    @Test(arguments: [500, 800, 1400] as [CGFloat])
    func `the plan has as many columns as the count says`(width: CGFloat) {
        #expect(DashboardGridPlan.columns(forWidth: width).count == DashboardGridPlan.columnCount(forWidth: width))
    }

    @Test
    func `three columns keep the large cards side by side and the tall one apart`() {
        let columns = DashboardGridPlan.columns(forWidth: 1400)
        #expect(columns[0].first == .events)
        #expect(columns[1].first == .photos)
        #expect(columns[2].first == .tasks)
    }
}
