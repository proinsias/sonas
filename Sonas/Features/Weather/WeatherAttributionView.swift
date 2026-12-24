import SwiftUI
@preconcurrency import WeatherKit

// MARK: - WeatherAttributionView

/// The credits Sonas must show wherever it shows weather.
///
/// - WeatherKit: the Apple Weather mark and a link to Apple's "other data sources" page are required
///   in any app that displays weather data from Apple
///   (https://developer.apple.com/weatherkit/get-started/#attribution-requirements). Apple TV cannot open
///   web pages, so it shows Apple's legal attribution text instead, as `WeatherAttribution` suggests.
/// - Open-Meteo: the air quality index is licensed under CC BY 4.0, which requires a credit.
///
/// `showsLinks` is false on the compact dashboard card, where the whole card is one tap target. The links
/// appear in the expanded weather view and in Settings > About.
struct WeatherAttributionView: View {
    /// Show the Open-Meteo credit (only when an air quality value is on screen).
    var showsAirQualityCredit = true
    /// Show the tappable links (false inside a card that is itself a button).
    var showsLinks = true

    @Environment(\.colorScheme) private var colorScheme
    @State private var attribution: WeatherAttribution?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                mark
                #if !os(tvOS)
                    if showsLinks, let legalPage = attribution?.legalPageURL {
                        Link("Other data sources", destination: legalPage)
                    }
                #endif
            }
            #if os(tvOS)
                if let text = attribution?.legalAttributionText, !text.isEmpty {
                    Text(text)
                }
            #endif
            if showsAirQualityCredit {
                #if os(tvOS)
                    Text(AppLinks.openMeteoCredit)
                #else
                    if showsLinks {
                        Link(AppLinks.openMeteoCredit, destination: AppLinks.openMeteo)
                    } else {
                        Text(AppLinks.openMeteoCredit)
                    }
                #endif
            }
        }
        .font(.caption2)
        .foregroundStyle(Color.secondaryLabel)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("WeatherAttribution")
        .task { await loadAttribution() }
    }

    /// Apple's combined " Weather" image, in the variant for the current appearance. Falls back to text
    /// while the image loads or when WeatherKit is unavailable (mock runs, no network).
    @ViewBuilder
    private var mark: some View {
        if let markURL = Self.markURL(for: attribution, colorScheme: colorScheme) {
            AsyncImage(url: markURL) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Text(AppLinks.appleWeatherMark)
            }
            .frame(height: Self.markHeight)
            .accessibilityLabel(attribution?.serviceName ?? "Apple Weather")
        } else {
            Text(AppLinks.appleWeatherMark)
                .accessibilityLabel("Apple Weather")
        }
    }

    #if os(tvOS)
        private static let markHeight: CGFloat = 24
    #else
        private static let markHeight: CGFloat = 12
    #endif

    /// The dark variant is drawn for dark backgrounds, the light variant for light ones.
    static func markURL(for attribution: WeatherAttribution?, colorScheme: ColorScheme) -> URL? {
        guard let attribution else { return nil }
        return colorScheme == .dark ? attribution.combinedMarkDarkURL : attribution.combinedMarkLightURL
    }

    private func loadAttribution() async {
        // Mock runs (UI tests, previews) have no WeatherKit entitlement; the text mark stands in.
        guard ProcessInfo.processInfo.environment["USE_MOCK_WEATHER"] != "1" else { return }
        do {
            attribution = try await WeatherKit.WeatherService.shared.attribution
        } catch {
            SonasLogger.error(SonasLogger.weather, "WeatherAttributionView: attribution unavailable", error: error)
        }
    }
}
