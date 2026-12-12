import SwiftUI

// MARK: - HomeHeroView

/// The iPhone dashboard's glanceable top card: time and date on the left, current weather on the
/// right. Replaces the stand-alone Clock card on phones, where the weather card sat far below the fold.
struct HomeHeroView: View {
    let weatherVM: WeatherViewModel

    @State private var config = AppConfiguration.shared
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 54

    var body: some View {
        HStack(alignment: .center, spacing: Layout.spacingL) {
            clock
            Spacer(minLength: Layout.spacingM)
            weather
        }
        .padding(Layout.panelPadding)
        .frame(maxWidth: .infinity)
        .sonasCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityIdentifier("ClockPanel")
    }

    private var clock: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 2) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.displayNumeral(size: timeSize))
                    .monospacedDigit()
                    .numericTransition(value: context.date.formatted(.dateTime.hour().minute()))
                    .foregroundStyle(Color.panelForeground)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(context.date, format: .dateTime.weekday(.wide).month().day())
                    .font(.subheadline)
                    .foregroundStyle(Color.secondaryLabel)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var weather: some View {
        if let snapshot = weatherVM.snapshot {
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: Layout.spacingS) {
                    Image(systemName: snapshot.conditionSymbolName)
                        .symbolRenderingMode(.multicolor)
                        .font(.title)
                        .accessibilityHidden(true)
                    Text(temperature(snapshot.temperature))
                        .font(.dataLarge)
                        .monospacedDigit()
                        .numericTransition(value: snapshot.temperature)
                        .foregroundStyle(Color.panelForeground)
                }
                Text(snapshot.conditionDescription)
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryLabel)
                    .lineLimit(1)
            }
        } else if weatherVM.isLoading {
            ProgressView()
        }
    }

    private func temperature(_ celsius: Double) -> String {
        TemperatureFormat.string(celsius: celsius, useFahrenheit: config.useFahrenheit)
    }

    private var accessibilitySummary: String {
        let time = Date.now.formatted(.dateTime.hour().minute())
        guard let snapshot = weatherVM.snapshot else { return "Time \(time)" }
        return "Time \(time). \(snapshot.conditionDescription), \(temperature(snapshot.temperature))"
    }
}
