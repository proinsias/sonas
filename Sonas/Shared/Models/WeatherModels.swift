import Foundation

// MARK: - WeatherSnapshot

/// Current weather conditions for the configured home location.
struct WeatherSnapshot: Equatable {
    let temperature: Double // Celsius
    let feelsLike: Double // Celsius
    let conditionDescription: String
    let conditionSymbolName: String // SF Symbol name
    let humidity: Double // 0.0 – 1.0
    let windSpeed: Double // km/h
    let windDirection: Double // degrees, 0 = north
    let windCompassLabel: String // e.g., "NNW"
    let pressure: Double // hPa
    let pressureTrend: PressureTrend
    let airQualityIndex: Int? // nil when AQI fetch failed
    let aiqCategory: AQICategory?
    let sunriseTime: Date
    let sunsetTime: Date
    let moonPhase: MoonPhase
    let fetchedAt: Date
}

// MARK: - DayForecast

/// One day's forecast entry for the 7-day strip.
struct DayForecast: Identifiable, Equatable {
    let id: String // ISO date string "yyyy-MM-dd" — stable across re-fetches
    let date: Date
    let highTemperature: Double // Celsius
    let lowTemperature: Double // Celsius
    let conditionSymbolName: String
    let conditionDescription: String
    let precipitationChance: Double // 0.0 – 1.0
}

// MARK: - PressureTrend

enum PressureTrend: String, Equatable {
    case rising = "Rising"
    case steady = "Steady"
    case falling = "Falling"

    var symbolName: String {
        switch self {
        case .rising: "arrow.up.right"
        case .steady: "arrow.right"
        case .falling: "arrow.down.right"
        }
    }
}

// MARK: - MoonPhase

enum MoonPhase: String, CaseIterable, Equatable {
    case newMoon = "New Moon"
    case waxingCrescent = "Waxing Crescent"
    case firstQuarter = "First Quarter"
    case waxingGibbous = "Waxing Gibbous"
    case fullMoon = "Full Moon"
    case waningGibbous = "Waning Gibbous"
    case lastQuarter = "Last Quarter"
    case waningCrescent = "Waning Crescent"

    var displayName: String {
        rawValue
    }

    var symbolName: String {
        switch self {
        case .newMoon: Icon.moonNew
        case .waxingCrescent: Icon.moonWaxingCrescent
        case .firstQuarter: Icon.moonFirstQuarter
        case .waxingGibbous: Icon.moonWaxingGibbous
        case .fullMoon: Icon.moonFull
        case .waningGibbous: Icon.moonWaningGibbous
        case .lastQuarter: Icon.moonLastQuarter
        case .waningCrescent: Icon.moonWaningCrescent
        }
    }

    /// The phase at `fraction` of the lunar cycle: 0 is new, 0.5 full, and 1 new again. The app maps WeatherKit's
    /// own phase (`WeatherService`); this is for sources that give a fraction.
    ///
    /// Each phase covers the eighth of the cycle centred on it, so the new moon runs from 0.9375 round to 0.0625.
    /// The old switch ended in `default: waningCrescent`, which put the last sixteenth (0.9375 to 1) there too.
    init(fraction: Double) {
        guard fraction.isFinite else {
            self = .newMoon
            return
        }
        let cycle = fraction - fraction.rounded(.down) // wrapped into 0 ..< 1
        // Shifting by half an eighth makes each phase's eighth start at a whole number.
        let eighth = Int(((cycle + 0.0625) * 8).rounded(.down)) % Self.allCases.count
        self = Self.allCases[eighth]
    }
}

// MARK: - AQICategory

enum AQICategory: Equatable {
    case good // 0–50
    case moderate // 51–100
    case unhealthySensitive // 101–150
    case unhealthy // 151–200
    case veryUnhealthy // 201–300
    case hazardous // 301+

    init(usAQI: Int) {
        switch usAQI {
        case 0 ... 50: self = .good
        case 51 ... 100: self = .moderate
        case 101 ... 150: self = .unhealthySensitive
        case 151 ... 200: self = .unhealthy
        case 201 ... 300: self = .veryUnhealthy
        default: self = .hazardous
        }
    }

    var label: String {
        switch self {
        case .good: "Good"
        case .moderate: "Moderate"
        case .unhealthySensitive: "Unhealthy for Sensitive"
        case .unhealthy: "Unhealthy"
        case .veryUnhealthy: "Very Unhealthy"
        case .hazardous: "Hazardous"
        }
    }

    var color: String { // Hex string for SwiftUI Color(hex:)
        switch self {
        case .good: "#00E400"
        case .moderate: "#FFFF00"
        case .unhealthySensitive: "#FF7E00"
        case .unhealthy: "#FF0000"
        case .veryUnhealthy: "#8F3F97"
        case .hazardous: "#7E0023"
        }
    }
}

// MARK: - Loading placeholders

extension WeatherSnapshot {
    /// A stand-in for a loading skeleton. No air quality, so the compact card draws the pressure cell, as it does
    /// when that fetch fails.
    static func placeholder(now: Date) -> WeatherSnapshot {
        WeatherSnapshot(
            temperature: 20,
            feelsLike: 20,
            conditionDescription: "Placeholder",
            conditionSymbolName: "cloud.sun.fill",
            humidity: 0.5,
            windSpeed: 10,
            windDirection: 0,
            windCompassLabel: "N",
            pressure: 1013,
            pressureTrend: .steady,
            airQualityIndex: nil,
            aiqCategory: nil,
            sunriseTime: now,
            sunsetTime: now,
            moonPhase: .newMoon,
            fetchedAt: now
        )
    }
}

extension DayForecast {
    /// Seven stand-in days for a loading skeleton.
    static func placeholders(now: Date, calendar: Calendar = .current) -> [DayForecast] {
        (0 ..< 7).map { offset in
            DayForecast(
                id: "placeholder-\(offset)",
                date: calendar.date(byAdding: .day, value: offset, to: now) ?? now,
                highTemperature: 20,
                lowTemperature: 10,
                conditionSymbolName: "cloud.sun.fill",
                conditionDescription: "Placeholder",
                precipitationChance: 0
            )
        }
    }
}
