import CoreGraphics
@testable import Sonas
import Testing

// MARK: - DashboardGridFramesTests

/// `DashboardColumnsLayout` places the iPad and Mac cards where `DashboardGridPlan.frames` says, so the column
/// math is checked here without SwiftUI.
@Suite("DashboardGridPlan frames")
struct DashboardGridFramesTests {
    private static let spacing: CGFloat = 24
    private static let heights: [DashboardPanel: CGFloat] = [
        .events: 300, .family: 120, .weather: 200, .photos: 320, .tasks: 400, .nowPlaying: 150
    ]

    @Test
    func `given three columns when planning frames then each column stacks its cards with the spacing between`() {
        // 3 x 360 + 2 x 24 = 1128
        let frames = DashboardGridPlan.frames(forWidth: 1128, spacing: Self.spacing, heights: Self.heights)

        #expect(frames[.events] == CGRect(x: 0, y: 0, width: 360, height: 300))
        #expect(frames[.family] == CGRect(x: 0, y: 324, width: 360, height: 120))
        #expect(frames[.photos] == CGRect(x: 384, y: 0, width: 360, height: 320))
        #expect(frames[.weather] == CGRect(x: 384, y: 344, width: 360, height: 200))
        #expect(frames[.tasks] == CGRect(x: 768, y: 0, width: 360, height: 400))
        #expect(frames[.nowPlaying] == CGRect(x: 768, y: 424, width: 360, height: 150))
    }

    @Test
    func `given one column when planning frames then the cards follow the glance order`() {
        let frames = DashboardGridPlan.frames(forWidth: 500, spacing: Self.spacing, heights: Self.heights)
        let order = frames.sorted { $0.value.minY < $1.value.minY }.map(\.key)

        #expect(order == [.events, .family, .weather, .tasks, .photos, .nowPlaying])
        #expect(frames.values.allSatisfy { $0.minX == 0 && $0.width == 500 })
        #expect(frames[.nowPlaying]?.minY == 1460)
    }

    @Test(arguments: [500, 800, 1400] as [CGFloat])
    func `given any width when planning frames then every card has a frame and none overlap`(width: CGFloat) {
        let frames = Array(DashboardGridPlan.frames(forWidth: width, spacing: Self.spacing, heights: Self.heights))

        #expect(frames.count == DashboardPanel.allCases.count)
        for (index, first) in frames.enumerated() {
            for second in frames.dropFirst(index + 1) {
                #expect(!first.value.intersects(second.value), "\(first.key) overlaps \(second.key)")
            }
        }
    }

    @Test
    func `given a card with no height when planning frames then it gets no frame and the next card moves up`() {
        var heights = Self.heights
        heights[.family] = nil

        let frames = DashboardGridPlan.frames(forWidth: 1128, spacing: Self.spacing, heights: heights)

        #expect(frames[.family] == nil)
        #expect(frames[.events]?.minY == 0)
        #expect(frames.count == DashboardPanel.allCases.count - 1)
    }

    @Test(arguments: [(0, 0), (500, 500), (700, 338), (1128, 360)] as [(CGFloat, CGFloat)])
    func `given a width when sizing columns then each column gets its share after the gaps`(
        width: CGFloat, expected: CGFloat
    ) {
        #expect(DashboardGridPlan.columnWidth(forWidth: width, spacing: Self.spacing) == expected)
    }
}
