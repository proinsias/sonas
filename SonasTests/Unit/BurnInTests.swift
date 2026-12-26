import CoreGraphics
import Foundation
@testable import Sonas
import Testing

@Suite("Burn-in protection")
struct BurnInTests {
    private let schedule = BurnInSchedule(idleInterval: 600, duration: 90, maxShift: 6)
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    @Test
    func `starts only after the idle interval`() {
        #expect(!schedule.shouldStart(now: t0.addingTimeInterval(599), lastActivity: t0))
        #expect(schedule.shouldStart(now: t0.addingTimeInterval(600), lastActivity: t0))
    }

    @Test
    func `ends after the configured duration`() {
        #expect(!schedule.shouldEnd(now: t0.addingTimeInterval(89), startedAt: t0))
        #expect(schedule.shouldEnd(now: t0.addingTimeInterval(90), startedAt: t0))
    }

    @Test
    func `pixel shift cycles within bounds and actually moves`() {
        var seen = Set<String>()
        for minute in -20 ... 40 {
            let shift = schedule.pixelShift(minuteIndex: minute)
            #expect(abs(shift.width) <= 6 && abs(shift.height) <= 6)
            seen.insert("\(shift.width),\(shift.height)")
        }
        #expect(seen.count == 8)
    }

    @Test(arguments: [(-1.0, 0.0), (0.0, 0.0), (7.5, 0.5), (15.0, 1.0), (21.0, 1.0)])
    func `given a photo shown for a while then its zoom grows and holds at the end`(
        secondsShown: Double, expected: Double
    ) {
        let progress = AmbientMotion.zoomProgress(shownAt: t0, now: t0 + secondsShown, interval: 15)
        #expect(progress == expected)
    }

    @Test(arguments: [0.0, 1.0, 12.5, 47.0, 300.0, 86400.0])
    func `ambient clock always stays fully on screen`(time: Double) {
        let container = CGSize(width: 1920, height: 1080)
        let content = CGSize(width: 520, height: 220)
        let origin = AmbientMotion.origin(at: time, container: container, content: content)
        #expect(origin.x >= 0 && origin.x <= container.width - content.width)
        #expect(origin.y >= 0 && origin.y <= container.height - content.height)
    }

    @Test
    func `ambient clock moves over time`() {
        let container = CGSize(width: 1920, height: 1080)
        let content = CGSize(width: 520, height: 220)
        let start = AmbientMotion.origin(at: 0, container: container, content: content)
        let later = AmbientMotion.origin(at: 10, container: container, content: content)
        #expect(start != later)
    }
}
