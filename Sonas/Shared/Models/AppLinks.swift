import Foundation

// MARK: - AppLinks

/// Fixed web addresses that Sonas shows to people: its privacy policy and the credits that its data
/// sources ask for. App Review checks that the privacy policy can be opened from inside the app
/// (Guideline 5.1.1(i)), and WeatherKit and Open-Meteo each require a visible credit.
enum AppLinks {
    /// The privacy policy, published from `PRIVACY.md` in the public repository. Change this if you
    /// distribute your own build with its own policy (see "If you build or distribute your own copy").
    static let privacyPolicy = url("https://github.com/proinsias/sonas/blob/main/PRIVACY.md")

    /// Open-Meteo, which supplies the air quality index under CC BY 4.0. Its terms ask for a credit that
    /// links to the site.
    static let openMeteo = url("https://open-meteo.com/")

    /// Text for the Open-Meteo credit, shown beside the air quality index.
    static let openMeteoCredit = "Air quality data by Open-Meteo.com (CC BY 4.0)"

    /// Text stand-in for the Apple Weather mark, for screens that cannot load the mark's image (Apple Watch,
    /// or before WeatherKit's attribution has loaded). The first character is the Apple logo in Apple's
    /// system fonts.
    static let appleWeatherMark = "\u{F8FF} Weather"

    /// Builds a URL from a literal written in this file. A literal that does not parse is a programming
    /// error, caught the first time any test touches `AppLinks`.
    private static func url(_ string: StaticString) -> URL {
        guard let url = URL(string: "\(string)") else {
            preconditionFailure("AppLinks: invalid URL literal \(string)")
        }
        return url
    }
}
