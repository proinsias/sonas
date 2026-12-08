import Foundation
@testable import Sonas
import Testing

/// `WeatherFormat` must follow the locale's units rather than printing the model's km/h and hPa.
///
/// Assertions use `contains` for the number and unit separately: Foundation may join them with a
/// regular or a non-breaking space depending on OS version, which is not what is under test.
@Suite("WeatherFormat")
struct WeatherFormatTests {
    private static let us = Locale(identifier: "en_US")
    private static let germany = Locale(identifier: "de_DE")

    @Test
    func `wind uses mph in the US`() {
        // 20 km/h = 12.43 mph, shown as a whole number.
        let text = WeatherFormat.wind(kilometersPerHour: 20, locale: Self.us)
        #expect(text.contains("12"))
        #expect(text.contains("mph"))
        #expect(!text.contains("km/h"))
    }

    @Test
    func `wind uses kilometres per hour in Germany`() {
        let text = WeatherFormat.wind(kilometersPerHour: 20, locale: Self.germany)
        #expect(text.contains("20"))
        #expect(text.contains("km/h"))
    }

    @Test
    func `wind appends the compass direction`() {
        let text = WeatherFormat.wind(kilometersPerHour: 20, compass: "NW", locale: Self.us)
        #expect(text.hasSuffix(" NW"))
    }

    @Test
    func `wind omits an empty compass direction`() {
        let text = WeatherFormat.wind(kilometersPerHour: 20, compass: "", locale: Self.us)
        #expect(!text.hasSuffix(" "))
    }

    @Test
    func `pressure uses inches of mercury with decimals in the US`() {
        // 1013.25 hPa = 29.921 inHg: decimals matter on this scale.
        let text = WeatherFormat.pressure(hectopascals: 1013.25, locale: Self.us)
        #expect(text.contains("29.92"))
        #expect(text.contains("inHg"))
    }

    @Test
    func `pressure has no grouping separator`() {
        let text = WeatherFormat.pressure(hectopascals: 1013.25, locale: Self.germany)
        #expect(text.contains("1013"))
        #expect(!text.contains("1.013"))
    }

    @Test(arguments: [(0.68, "68%"), (0.0, "0%"), (1.0, "100%"), (0.555, "56%")])
    func `percent rounds to whole numbers`(fraction: Double, expected: String) {
        #expect(WeatherFormat.percent(fraction, locale: Self.us) == expected)
    }
}
