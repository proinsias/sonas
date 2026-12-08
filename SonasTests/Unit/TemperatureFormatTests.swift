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
