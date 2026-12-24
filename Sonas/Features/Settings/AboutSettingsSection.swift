import SwiftUI

// MARK: - AboutSettingsSection

/// Settings > About: the privacy policy (App Review Guideline 5.1.1(i) asks for it inside the app, not
/// only in App Store Connect), the weather data credits, and the version that App Review and support
/// questions refer to.
struct AboutSettingsSection: View {
    var body: some View {
        Section("About") {
            Link(destination: AppLinks.privacyPolicy) {
                Label("Privacy Policy", systemImage: "hand.raised")
            }
            .accessibilityIdentifier("PrivacyPolicyLink")
            .accessibilityInfo("Privacy Policy", hint: "Opens the Sonas privacy policy in your browser")

            WeatherAttributionView()

            LabeledContent("Version", value: Self.versionText(Bundle.main.infoDictionary ?? [:]))
        }
    }

    /// "1.0.0 (1)" from the bundle's marketing version and build number.
    static func versionText(_ info: [String: Any]) -> String {
        let version = info["CFBundleShortVersionString"] as? String ?? "–"
        guard let build = info["CFBundleVersion"] as? String, !build.isEmpty else { return version }
        return "\(version) (\(build))"
    }
}
