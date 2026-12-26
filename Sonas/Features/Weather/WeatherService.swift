@preconcurrency import CoreLocation
import Foundation
@preconcurrency import WeatherKit

// MARK: - WeatherServiceProtocol (T044)

protocol WeatherServiceProtocol: AnyObject, Sendable {
    /// Fetch current weather + 7-day forecast for the given coordinate.
    func fetchWeather(for coordinate: CLLocationCoordinate2D) async throws
        -> (current: WeatherSnapshot, forecast: [DayForecast])
}

// MARK: - WeatherServiceError

enum WeatherServiceError: LocalizedError {
    case locationNotConfigured
    case weatherKitUnavailable(Error)
    case aqiFetchFailed(Error)

    var errorDescription: String? {
        switch self {
        case .locationNotConfigured:
            "Set your home location in Settings to view weather."
        case .weatherKitUnavailable:
            "Weather service is unavailable"
        case .aqiFetchFailed:
            nil // Non-fatal — weather still shown without AQI
        }
    }
}

// MARK: - WeatherService (T046)

// Concurrent async let for WeatherKit + Open-Meteo AQI per research.md §Decision 2.

@MainActor
final class WeatherService: WeatherServiceProtocol {
    private let weatherService = WeatherKit.WeatherService.shared
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchWeather(for coordinate: CLLocationCoordinate2D) async throws
        -> (current: WeatherSnapshot, forecast: [DayForecast]) {
        guard CLLocationCoordinate2DIsValid(coordinate) else {
            throw WeatherServiceError.locationNotConfigured
        }
        SonasLogger.weather.info("WeatherService: fetching weather")
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        async let weatherKitResult = fetchWeatherKit(location: location)
        async let aqiResult = fetchAQI(coordinate: coordinate)
        let (wk, aqiValue) = try await (weatherKitResult, aqiResult)
        return (makeSnapshot(from: wk, aqiValue: aqiValue), makeForecast(from: wk))
    }

    // MARK: - Private helpers

    private func makeSnapshot(
        from wk: (current: CurrentWeather, daily: Forecast<DayWeather>),
        aqiValue: Int?
    ) -> WeatherSnapshot {
        // `first`, not `[0]`: an empty daily forecast must not crash the app (Guideline 2.1).
        let today = wk.daily.first
        return WeatherSnapshot(
            temperature: wk.current.temperature.converted(to: .celsius).value,
            feelsLike: wk.current.apparentTemperature.converted(to: .celsius).value,
            conditionDescription: wk.current.condition.description,
            conditionSymbolName: wk.current.symbolName,
            humidity: wk.current.humidity,
            windSpeed: wk.current.wind.speed.converted(to: .kilometersPerHour).value,
            windDirection: Double(wk.current.wind.direction.value),
            windCompassLabel: wk.current.wind.compassDirection.abbreviation,
            pressure: wk.current.pressure.converted(to: .hectopascals).value,
            pressureTrend: PressureTrend(weatherKitTrend: wk.current.pressureTrend),
            airQualityIndex: aqiValue,
            aiqCategory: aqiValue.map { AQICategory(usAQI: $0) },
            sunriseTime: today?.sun.sunrise ?? .now,
            sunsetTime: today?.sun.sunset ?? .now,
            moonPhase: today.map { MoonPhase(weatherKit: $0.moon.phase) } ?? .newMoon,
            fetchedAt: .now
        )
    }

    private func makeForecast(
        from wk: (current: CurrentWeather, daily: Forecast<DayWeather>)
    ) -> [DayForecast] {
        wk.daily.prefix(7).map { day in
            DayForecast(
                id: Self.dayID(for: day.date),
                date: day.date,
                highTemperature: day.highTemperature.converted(to: .celsius).value,
                lowTemperature: day.lowTemperature.converted(to: .celsius).value,
                conditionSymbolName: day.symbolName,
                conditionDescription: day.condition.description,
                precipitationChance: day.precipitationChance
            )
        }
    }

    /// The local calendar date of `date` as `yyyy-MM-dd`, the forecast day's id. `ISO8601DateFormatter` wrote
    /// it in GMT, which east of UTC (Ireland in summer) is the day before.
    nonisolated static func dayID(for date: Date, calendar: Calendar = .current) -> String {
        calendar.startOfDay(for: date)
            .formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day())
    }

    private func fetchWeatherKit(location: CLLocation) async throws
        -> (current: CurrentWeather, daily: Forecast<DayWeather>) {
        do {
            let weather = try await weatherService.weather(
                for: location,
                including: .current, .daily
            )
            return (weather.0, weather.1)
        } catch {
            throw WeatherServiceError.weatherKitUnavailable(error)
        }
    }

    /// Seconds to wait for the AQI. The weather waits for it, so a stalled server must not hold the panel, or the
    /// background refresh, for URLSession's default 60 s.
    static let aqiTimeout: TimeInterval = 10

    /// The US AQI from Open-Meteo, or nil on any failure: the AQI is optional, so it never fails the weather.
    func fetchAQI(coordinate: CLLocationCoordinate2D) async -> Int? {
        let urlString = "https://air-quality-api.open-meteo.com/v1/air-quality"
            + "?latitude=\(coordinate.latitude)"
            + "&longitude=\(coordinate.longitude)"
            + "&current=us_aqi"
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = Self.aqiTimeout
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                SonasLogger.weather.warning("WeatherService: AQI fetch returned non-200")
                return nil
            }
            let decoded = try JSONDecoder().decode(OpenMeteoAQIResponse.self, from: data)
            return decoded.current.usAQI
        } catch {
            SonasLogger.error(SonasLogger.weather, "WeatherService: AQI fetch failed", error: error)
            return nil // AQI failure is non-fatal
        }
    }
}

// MARK: - Open-Meteo AQI response

private struct OpenMeteoAQIResponse: Decodable {
    let current: OpenMeteoCurrentAQI
}

private struct OpenMeteoCurrentAQI: Decodable {
    let usAQI: Int?

    enum CodingKeys: String, CodingKey {
        case usAQI = "us_aqi"
    }
}

// MARK: - WeatherKit bridging extensions

private extension PressureTrend {
    init(weatherKitTrend: WeatherKit.PressureTrend) {
        switch weatherKitTrend {
        case .rising: self = .rising
        case .steady: self = .steady
        case .falling: self = .falling
        @unknown default: self = .steady
        }
    }
}

private extension WeatherKit.Wind.CompassDirection {
    var abbreviation: String {
        switch self {
        case .north: return "N"
        case .northNortheast: return "NNE"
        case .northeast: return "NE"
        case .eastNortheast: return "ENE"
        case .east: return "E"
        case .eastSoutheast: return "ESE"
        case .southeast: return "SE"
        case .southSoutheast: return "SSE"
        case .south: return "S"
        case .southSouthwest: return "SSW"
        case .southwest: return "SW"
        case .westSouthwest: return "WSW"
        case .west: return "W"
        case .westNorthwest: return "WNW"
        case .northwest: return "NW"
        case .northNorthwest: return "NNW"
        @unknown default: return "—"
        }
    }
}

// MARK: - MoonPhase mapping from WeatherKit

private extension MoonPhase {
    /// Dictionary lookup avoids a 9-branch switch that would exceed cyclomatic_complexity threshold.
    /// Fallback to .newMoon mirrors the @unknown default in the previous switch implementation.
    static let weatherKitMapping: [WeatherKit.MoonPhase: MoonPhase] = [
        .new: .newMoon,
        .waxingCrescent: .waxingCrescent,
        .firstQuarter: .firstQuarter,
        .waxingGibbous: .waxingGibbous,
        .full: .fullMoon,
        .waningGibbous: .waningGibbous,
        .lastQuarter: .lastQuarter,
        .waningCrescent: .waningCrescent
    ]

    init(weatherKit phase: WeatherKit.MoonPhase) {
        self = Self.weatherKitMapping[phase] ?? .newMoon
    }
}
