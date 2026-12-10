import Foundation
@testable import Sonas
import Testing

@Suite("TemperatureFormat")
struct TemperatureFormatTests {
    @Test(arguments: [
        (20.0, false, "20°"), (20.0, true, "68°"), (-5.4, false, "-5°"), (0.0, true, "32°"), (21.5, false, "22°")
    ])
    func `formats whole degrees in the chosen unit`(celsius: Double, fahrenheit: Bool, expected: String) {
        #expect(TemperatureFormat.string(celsius: celsius, useFahrenheit: fahrenheit) == expected)
    }
}

// MARK: - Default unit

@MainActor
@Suite("Temperature unit default")
struct TemperatureUnitDefaultTests {
    private func makeConfig(region: String) -> AppConfiguration {
        let suite = "TemperatureUnitDefaultTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        return AppConfiguration(defaults: defaults, locale: Locale(identifier: "en_\(region)"))
    }

    @Test(arguments: [("US", true), ("GB", false), ("IE", false), ("CA", false)])
    func `follows the region until the user chooses`(region: String, fahrenheit: Bool) {
        #expect(makeConfig(region: region).useFahrenheit == fahrenheit)
    }

    @Test(arguments: ["US", "GB"])
    func `keeps the user's choice whatever the region`(region: String) {
        let config = makeConfig(region: region)
        config.useFahrenheit = false
        #expect(config.useFahrenheit == false)
        config.useFahrenheit = true
        #expect(config.useFahrenheit)
    }
}
