@preconcurrency import CoreLocation
import Foundation

// MARK: - WeatherServiceMock (T045)

// Returns fixture WeatherSnapshot with all 8 required fields populated.
// Active when USE_MOCK_WEATHER=1 environment variable is set.

final class WeatherServiceMock: WeatherServiceProtocol, @unchecked Sendable {
    func fetchWeather(for _: CLLocationCoordinate2D) async throws
        -> (current: WeatherSnapshot, forecast: [DayForecast]) {
        (Self.currentFixture, Self.forecastFixtures)
    }

    // MARK: Fixtures

    /// Today at the given time; falls back to now if the calendar cannot compute it.
    private static func today(hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }

    static let currentFixture = WeatherSnapshot(
        temperature: 18.5,
        feelsLike: 16.2,
        conditionDescription: "Partly Cloudy",
        conditionSymbolName: "cloud.sun.fill",
        humidity: 0.72,
        windSpeed: 22.0,
        windDirection: 247.0,
        windCompassLabel: "WSW",
        pressure: 1013.25,
        pressureTrend: .steady,
        airQualityIndex: 42,
        aiqCategory: .good,
        sunriseTime: WeatherServiceMock.today(hour: 6, minute: 28),
        sunsetTime: WeatherServiceMock.today(hour: 20, minute: 14),
        moonPhase: .waxingGibbous,
        fetchedAt: .now,
    )

    static let forecastFixtures: [DayForecast] = (0 ..< 7).map { offset in
        let date = Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now
        let symbols = ["sun.max.fill", "cloud.sun.fill", "cloud.fill", "cloud.rain.fill"]
        let descriptions = ["Sunny", "Partly Cloudy", "Cloudy", "Light Rain"]
        // The local-date id the real service gives; GMT formatting wrote yesterday east of UTC.
        return DayForecast(
            id: WeatherService.dayID(for: date),
            date: date,
            highTemperature: Double.random(in: 14 ... 22),
            lowTemperature: Double.random(in: 6 ... 13),
            conditionSymbolName: symbols.randomElement() ?? "sun.max.fill",
            conditionDescription: descriptions.randomElement() ?? "Sunny",
            precipitationChance: Double.random(in: 0 ... 0.6),
        )
    }
}
