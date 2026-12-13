import Foundation
@testable import Sonas
import Testing

@Suite("Skeleton placeholders")
struct SkeletonPlaceholderTests {
    private static let now = Date(timeIntervalSince1970: 1_797_238_800) // 2026-12-14 09:00 UTC

    @Test
    func `placeholder tasks share one project and only the first has a due date`() {
        let tasks = TodoTask.placeholders(count: 3)
        #expect(tasks.map(\.id) == ["placeholder-0", "placeholder-1", "placeholder-2"])
        #expect(Set(tasks.map(\.projectID)).count == 1)
        #expect(tasks.map { $0.due?.string } == ["Today", nil, nil])
        #expect(tasks.allSatisfy { !$0.isCompleting && !$0.isCompleted })
    }

    @Test
    func `placeholder forecast has seven consecutive days with unique ids`() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let days = DayForecast.placeholders(now: Self.now, calendar: calendar)
        #expect(days.count == 7)
        #expect(Set(days.map(\.id)).count == 7)
        #expect(days.last?.date == Self.now.addingTimeInterval(6 * 86400))
    }

    @Test
    func `placeholder track is playing and has no artwork to fetch`() {
        let track = NowPlayingTrack.placeholder(now: Self.now)
        #expect(track.isPlaying)
        #expect(track.albumArtURL == nil)
    }

    @Test
    func `placeholder weather has no air quality so the card draws pressure`() {
        #expect(WeatherSnapshot.placeholder(now: Self.now).airQualityIndex == nil)
    }
}
