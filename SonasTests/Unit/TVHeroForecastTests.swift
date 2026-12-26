import Foundation
@testable import Sonas
import Testing

// MARK: - TVHeroForecastTests

/// The Apple TV hero shows today's high and low. A forecast loaded from the cache, or kept while WeatherKit keeps
/// failing, can start yesterday; taking its first day showed yesterday's high and low as today's.
@MainActor
@Suite("Apple TV hero forecast day")
struct TVHeroForecastTests {
    private static let calendar = Calendar(identifier: .gregorian)
    private static let todayStart = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
    private static let midday = todayStart.addingTimeInterval(12 * 3600)

    private static func day(_ offset: Int, high: Double) -> DayForecast {
        let date = calendar.date(byAdding: .day, value: offset, to: todayStart) ?? todayStart
        return DayForecast(
            id: "day\(offset)", date: date, highTemperature: high, lowTemperature: high - 8,
            conditionSymbolName: "sun.max.fill", conditionDescription: "Clear", precipitationChance: 0
        )
    }

    @Test
    func `given a live forecast starting today when the hero picks a day then it is today`() {
        let forecast = [Self.day(0, high: 14), Self.day(1, high: 16)]
        #expect(TVHeroPanel.today(in: forecast, now: Self.midday)?.id == "day0")
    }

    @Test
    func `given a cached forecast starting yesterday when the hero picks a day then it is today`() {
        let forecast = [Self.day(-1, high: 9), Self.day(0, high: 14), Self.day(1, high: 16)]
        #expect(TVHeroPanel.today(in: forecast, now: Self.midday)?.id == "day0")
    }

    @Test
    func `given a forecast that starts tomorrow when the hero picks a day then there is none`() {
        let forecast = [Self.day(1, high: 16)]
        #expect(TVHeroPanel.today(in: forecast, now: Self.midday) == nil)
    }
}
