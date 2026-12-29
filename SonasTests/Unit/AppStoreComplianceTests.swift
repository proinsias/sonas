import Foundation
@testable import Sonas
import Testing

/// Things App Review looks for that the code can pin down: the in-app privacy policy link, the weather
/// credits, and the version shown in Settings > About.
@Suite("App Store compliance")
struct AppStoreComplianceTests {
    @Test
    func `privacy policy link is a public https page`() {
        #expect(AppLinks.privacyPolicy.scheme == "https")
        #expect(AppLinks.privacyPolicy.host() == "github.com")
        #expect(AppLinks.privacyPolicy.path().hasSuffix("PRIVACY.md"))
    }

    @Test
    func `the Open-Meteo credit names the site and its licence`() {
        #expect(AppLinks.openMeteo.host() == "open-meteo.com")
        #expect(AppLinks.openMeteoCredit.contains("Open-Meteo.com"))
        #expect(AppLinks.openMeteoCredit.contains("CC BY 4.0"))
    }

    @Test
    func `the Apple Weather text mark names Apple Weather`() {
        #expect(AppLinks.appleWeatherMark.hasSuffix("Weather"))
    }

    @Test
    func `version shows the build number in brackets`() {
        let text = AboutSettingsSection.versionText(["CFBundleShortVersionString": "1.2.0", "CFBundleVersion": "7"])
        #expect(text == "1.2.0 (7)")
    }

    @Test
    func `version without a build number shows only the version`() {
        #expect(AboutSettingsSection.versionText(["CFBundleShortVersionString": "1.2.0"]) == "1.2.0")
    }

    @Test
    func `missing version shows a dash`() {
        #expect(AboutSettingsSection.versionText([:]) == "–")
    }
}
