import SwiftUI

// MARK: - WeatherPanelView (T050)

// Compact (dashboard card): current conditions, the three key attributes, 7-day strip.
// Expanded (detail screen / column): current conditions, every attribute, 7-day strip.
//
// The panel takes its natural height in both densities. It used to be clamped to the 200 pt
// `panelContentFrame()`, but its content is ~400 pt, so the attribute grid and forecast were
// cut off on every platform.

extension EnvironmentValues {
    /// True when a hero card above this panel already shows the current temperature and condition,
    /// so the compact card leaves that row out.
    @Entry var heroShowsCurrentConditions = false
}

struct WeatherPanelView: View {
    @State var viewModel: WeatherViewModel
    @State private var config = AppConfiguration.shared
    @Environment(\.panelDensity) private var density
    @Environment(\.heroShowsCurrentConditions) private var heroShowsConditions

    var body: some View {
        PanelView(
            title: "Weather",
            icon: Icon.weather,
            tint: AppSection.weather.tint,
            lastUpdated: viewModel.lastUpdated,
        ) {
            content
        }
        .task { await viewModel.run() }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading, viewModel.snapshot == nil {
            skeleton
        } else if let error = viewModel.error, viewModel.snapshot == nil {
            ErrorStateView(error: error) { Task { await viewModel.refresh() } }
        } else if let snapshot = viewModel.snapshot {
            weatherContent(snapshot: snapshot, forecast: viewModel.forecast)
                .staleDataBadge(isStale: viewModel.liveDataFailed, lastUpdated: viewModel.lastUpdated) {
                    Task { await viewModel.refresh() }
                }
        }
    }

    // MARK: - Main weather content

    /// The loading state is the real layout, built from a stand-in snapshot, so nothing shifts when data arrives.
    private var skeleton: some View {
        let now = Date.now
        return weatherContent(snapshot: .placeholder(now: now), forecast: DayForecast.placeholders(now: now))
            .skeleton(panelName: "Weather")
    }

    private func weatherContent(snapshot: WeatherSnapshot, forecast: [DayForecast]) -> some View {
        VStack(alignment: .leading, spacing: Layout.spacingL) {
            // The hero card above (phone, iPad and Mac dashboards) already shows these.
            if !(heroShowsConditions && density == .compact) {
                currentConditionsRow(snapshot: snapshot)
            }
            switch density {
            case .compact: keyAttributesRow(snapshot: snapshot)
            case .expanded: attributeGrid(snapshot: snapshot)
            }
            if !forecast.isEmpty {
                Divider().overlay(Color.divider)
                forecastStrip(forecast)
            }
            // Required credits for WeatherKit and Open-Meteo. The compact card is one tap target, so its
            // links live in the expanded view and in Settings > About.
            WeatherAttributionView(
                showsAirQualityCredit: snapshot.airQualityIndex != nil,
                showsLinks: density == .expanded
            )
        }
    }

    // MARK: - Current temperature + condition

    private func currentConditionsRow(snapshot: WeatherSnapshot) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(temperature(snapshot.temperature))
                    .font(.dataLarge)
                    .monospacedDigit()
                    .numericTransition(value: snapshot.temperature)
                    .foregroundStyle(Color.panelForeground)
                    .accessibilityLabel("Temperature: \(temperature(snapshot.temperature))")

                Text(snapshot.conditionDescription)
                    .font(.dataMedium)
                    .foregroundStyle(Color.panelForeground)

                Text("Feels like \(temperature(snapshot.feelsLike))")
                    .font(.dataSmall)
                    .foregroundStyle(Color.secondaryLabel)
            }

            Spacer()

            Image(systemName: snapshot.conditionSymbolName)
                .font(.largeTitle)
                .imageScale(.large)
                .symbolRenderingMode(.multicolor)
                .accessibilityLabel(snapshot.conditionDescription)
        }
    }

    // MARK: - Compact: the three attributes people check most

    private func keyAttributesRow(snapshot: WeatherSnapshot) -> some View {
        HStack(alignment: .top, spacing: Layout.spacingS) {
            humidityCell(snapshot)
            windCell(snapshot)
            if let aqi = aqiCell(snapshot) {
                aqi
            } else {
                pressureCell(snapshot)
            }
        }
    }

    // MARK: - Expanded: every attribute

    private func attributeGrid(snapshot: WeatherSnapshot) -> some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Layout.spacingS), count: 3),
            spacing: Layout.spacingL
        ) {
            humidityCell(snapshot)
            windCell(snapshot)
            pressureCell(snapshot)
            if let aqi = aqiCell(snapshot) { aqi }
            WeatherAttributeCell(
                icon: Icon.sunrise,
                label: "Sunrise",
                value: snapshot.sunriseTime.formatted(.dateTime.hour().minute()),
            )
            WeatherAttributeCell(
                icon: Icon.sunset,
                label: "Sunset",
                value: snapshot.sunsetTime.formatted(.dateTime.hour().minute()),
            )
            WeatherAttributeCell(
                icon: snapshot.moonPhase.symbolName,
                label: "Moon",
                value: snapshot.moonPhase.displayName,
            )
        }
    }

    // MARK: - Attribute cells

    private func humidityCell(_ snapshot: WeatherSnapshot) -> WeatherAttributeCell {
        WeatherAttributeCell(icon: Icon.humidity, label: "Humidity", value: WeatherFormat.percent(snapshot.humidity))
    }

    private func windCell(_ snapshot: WeatherSnapshot) -> WeatherAttributeCell {
        WeatherAttributeCell(
            icon: Icon.windSpeed,
            label: "Wind",
            value: WeatherFormat.wind(kilometersPerHour: snapshot.windSpeed, compass: snapshot.windCompassLabel),
        )
    }

    private func pressureCell(_ snapshot: WeatherSnapshot) -> WeatherAttributeCell {
        WeatherAttributeCell(
            icon: Icon.pressure,
            label: "Pressure",
            value: WeatherFormat.pressure(hectopascals: snapshot.pressure),
        )
    }

    private func aqiCell(_ snapshot: WeatherSnapshot) -> WeatherAttributeCell? {
        guard let aqi = snapshot.airQualityIndex else { return nil }
        let category = snapshot.aiqCategory?.label
        return WeatherAttributeCell(
            icon: Icon.airQuality,
            label: "Air Quality",
            value: category.map { "\(aqi) · \($0)" } ?? "\(aqi)",
        )
    }

    // MARK: - 7-day forecast strip

    private func forecastStrip(_ forecast: [DayForecast]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Layout.spacingM) {
                ForEach(forecast) { day in
                    ForecastDayCell(day: day, useFahrenheit: config.useFahrenheit)
                }
            }
        }
    }

    // MARK: - Unit formatting

    /// Same format as every other screen ("22°"; the unit is chosen in Settings).
    private func temperature(_ celsius: Double) -> String {
        TemperatureFormat.string(celsius: celsius, useFahrenheit: config.useFahrenheit)
    }
}

// MARK: - WeatherAttributeCell

private struct WeatherAttributeCell: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: Layout.spacingXS) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(AppSection.weather.tint)
                .accessibilityHidden(true)
            Text(value)
                .font(.dataSmall)
                .foregroundStyle(Color.panelForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.timestamp)
                .foregroundStyle(Color.secondaryLabel)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }
}

// MARK: - ForecastDayCell

private struct ForecastDayCell: View {
    let day: DayForecast
    /// Passed in rather than read here so the strip re-renders when the unit setting changes.
    let useFahrenheit: Bool

    var body: some View {
        VStack(spacing: Layout.spacingXS) {
            Text(day.date, format: .dateTime.weekday(.abbreviated))
                .font(.timestamp)
                .foregroundStyle(Color.secondaryLabel)

            Image(systemName: day.conditionSymbolName)
                .font(.callout)
                .symbolRenderingMode(.multicolor)
                .frame(height: 22)
                .accessibilityHidden(true)

            Text(temperature(day.highTemperature))
                .font(.dataSmall.weight(.medium))
                .foregroundStyle(Color.panelForeground)

            Text(temperature(day.lowTemperature))
                .font(.timestamp)
                .foregroundStyle(Color.secondaryLabel)
        }
        .monospacedDigit()
        .frame(minWidth: 44)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(day.date.formatted(.dateTime.weekday(.wide))): "
                + "high \(temperature(day.highTemperature)), low \(temperature(day.lowTemperature)), "
                + day.conditionDescription,
        )
    }

    /// Fixes the old cell, which printed raw Celsius even when Fahrenheit was selected.
    private func temperature(_ celsius: Double) -> String {
        TemperatureFormat.string(celsius: celsius, useFahrenheit: useFahrenheit)
    }
}
