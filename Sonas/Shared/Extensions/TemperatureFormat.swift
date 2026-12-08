import Foundation

/// Temperature display shared by every platform.
enum TemperatureFormat {
    /// Whole-degree string in the chosen unit, e.g. "72°". The unit letter is omitted because the
    /// UI shows the active unit separately (tvOS footer chip, Settings toggle).
    ///
    /// ```
    /// TemperatureFormat.string(celsius: 20, useFahrenheit: false)  // "20°"
    /// TemperatureFormat.string(celsius: 20, useFahrenheit: true)   // "68°"
    /// ```
    static func string(celsius: Double, useFahrenheit: Bool) -> String {
        let value = useFahrenheit ? celsius * 9 / 5 + 32 : celsius
        return "\(Int(value.rounded()))°"
    }
}
