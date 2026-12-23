import SwiftUI

// MARK: - HomeHeroView

/// The iPhone dashboard's glanceable top card: time and date on the left, current weather on the
/// right. Replaces the stand-alone Clock card on phones, where the weather card sat far below the fold.
struct HomeHeroView: View {
    let weatherVM: WeatherViewModel

    @State private var config = AppConfiguration.shared
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 54

    /// The whole card follows the minute, not only the clock: VoiceOver reads the card as one label, and a
    /// label worked out outside the timeline kept reading the time the card was first drawn.
    var body: some View {
        TimelineView(.everyMinute) { context in
            HStack(alignment: .center, spacing: Layout.spacingL) {
                clock(at: context.date)
                Spacer(minLength: Layout.spacingM)
                weather
            }
            .padding(Layout.panelPadding)
            .frame(maxWidth: .infinity)
            .sonasCard()
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilitySummary(at: context.date))
            .accessibilityIdentifier("ClockPanel")
        }
    }

    private func clock(at date: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(date, format: .dateTime.hour().minute())
                .font(.displayNumeral(size: timeSize))
                .monospacedDigit()
                .numericTransition(value: date.formatted(.dateTime.hour().minute()))
                .foregroundStyle(Color.panelForeground)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(date, format: .dateTime.weekday(.wide).month().day())
                .font(.subheadline)
                .foregroundStyle(Color.secondaryLabel)
                .lineLimit(1)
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

    private func accessibilitySummary(at date: Date) -> String {
        let time = date.formatted(.dateTime.hour().minute())
        guard let snapshot = weatherVM.snapshot else { return "Time \(time)" }
        return "Time \(time). \(snapshot.conditionDescription), \(temperature(snapshot.temperature))"
    }
}
