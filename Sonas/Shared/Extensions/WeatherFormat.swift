import Foundation

/// Locale-aware display strings for weather measurements, shared by every platform.
///
/// The model stores wind in km/h and pressure in hPa (see `WeatherSnapshot`). Previously the UI
/// printed those units verbatim, so a US user saw "72°" next to "19 km/h" and "1013 hPa".
/// Formatting through `Measurement` with a weather *usage* lets Foundation pick the unit people
/// expect in their region (mph and inHg in the US; km/h or m/s and hPa elsewhere).
///
/// Every function takes a `locale` so tests can pin one; the UI uses the default.
enum WeatherFormat {
    /// Wind speed in the locale's wind unit, whole numbers, with an optional compass suffix.
    ///
    /// ```
    /// WeatherFormat.wind(kilometersPerHour: 20, compass: "NW", locale: Locale(identifier: "en_US"))
    /// // "12 mph NW"
    /// ```
    /// - Parameters:
    ///   - kilometersPerHour: Speed as stored on the model.
    ///   - compass: Optional direction label such as "NW", appended after the speed.
    ///   - locale: Locale that decides the unit and number formatting.
    static func wind(
        kilometersPerHour: Double,
        compass: String? = nil,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let style = Measurement<UnitSpeed>.FormatStyle(
            width: .abbreviated,
            locale: locale,
            usage: .wind,
            numberFormatStyle: .number.precision(.fractionLength(0))
        )
        let speed = Measurement(value: kilometersPerHour, unit: UnitSpeed.kilometersPerHour).formatted(style)
        guard let compass, !compass.isEmpty else { return speed }
        return "\(speed) \(compass)"
    }

    /// Barometric pressure in the locale's unit.
    ///
    /// Up to four significant digits and no grouping separator, which suits both scales:
    /// 1013.25 hPa reads "1013 hPa" and 29.92 inHg keeps its decimals (whole inches would
    /// round every reading to "30 inHg").
    ///
    /// ```
    /// WeatherFormat.pressure(hectopascals: 1013.25, locale: Locale(identifier: "en_US"))
    /// // "29.92 inHg"
    /// ```
    static func pressure(hectopascals: Double, locale: Locale = .autoupdatingCurrent) -> String {
        let style = Measurement<UnitPressure>.FormatStyle(
            width: .abbreviated,
            locale: locale,
            usage: .barometric,
            numberFormatStyle: .number.grouping(.never).precision(.significantDigits(1 ... 4))
        )
        return Measurement(value: hectopascals, unit: UnitPressure.hectopascals).formatted(style)
    }

    /// A 0...1 fraction as a whole percentage, e.g. humidity.
    ///
    /// ```
    /// WeatherFormat.percent(0.68, locale: Locale(identifier: "en_US"))  // "68%"
    /// ```
    static func percent(_ fraction: Double, locale: Locale = .autoupdatingCurrent) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }
}
