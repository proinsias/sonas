import SwiftUI

/// The menu bar popover: a compact glance at family, next event and weather, drawn on the same
/// panel surface and palette as the main window so the two read as one app.
struct MacMenuBarPopoverView: View {
    @Environment(MenuBarState.self) private var state
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: Layout.spacingL) {
            header

            Divider().background(Color.divider)

            locationSection
            eventSection
            weatherSection

            Divider().background(Color.divider)

            footer

            if state.isOffline, let lastUpdated = state.lastUpdated {
                Text("Last updated \(lastUpdated.formatted(.relative(presentation: .named)))")
                    .font(.timestamp)
                    .foregroundStyle(Color.errorRed)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(Layout.panelPadding)
        .frame(width: 300)
        .background(Color.panelBackground)
        .accessibilityIdentifier("MenuBarPopover")
        .task {
            await state.refresh()
        }
    }

    private var header: some View {
        HStack {
            Text("Sonas")
                .font(.headline)
                .foregroundStyle(Color.panelForeground)
            Spacer()
            if state.isOffline {
                Image(systemName: Icon.offline)
                    .foregroundStyle(Color.errorRed)
                    .accessibilityLabel("Offline")
            }
        }
    }

    /// Small uppercase section label with its icon. The identifier doubles as the visible text so
    /// UI tests (and VoiceOver) find each section by name.
    private func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.secondaryLabel)
            .textCase(.uppercase)
            .accessibilityIdentifier(title)
    }

    private var locationSection: some View {
        VStack(alignment: .leading, spacing: Layout.spacingS) {
            sectionHeader("Family Locations", icon: Icon.location)

            if state.familyLocations.isEmpty {
                emptyText("No data yet")
            } else {
                ForEach(state.familyLocations) { member in
                    HStack(spacing: Layout.spacingS) {
                        Circle()
                            .fill(member.isStale ? Color.secondaryLabel : Color.successGreen)
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(member.displayName)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.panelForeground)
                        Spacer()
                        Text(member.location?.placeName ?? "Unknown")
                            .font(.caption)
                            .foregroundStyle(Color.secondaryLabel)
                    }
                }
            }
        }
    }

    private var eventSection: some View {
        VStack(alignment: .leading, spacing: Layout.spacingS) {
            sectionHeader("Next Event", icon: Icon.calendar)

            if let event = state.nextEvent {
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.panelForeground)
                    Text(event.formattedTime)
                        .font(.caption)
                        .foregroundStyle(Color.accent)
                }
            } else {
                emptyText("No upcoming events")
            }
        }
    }

    private var weatherSection: some View {
        VStack(alignment: .leading, spacing: Layout.spacingS) {
            sectionHeader("Weather", icon: Icon.weather)

            if let weather = state.weatherSummary {
                HStack(spacing: Layout.spacingM) {
                    Image(systemName: weather.conditionSymbolName)
                        .symbolRenderingMode(.multicolor)
                        .font(.title2)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        Text(temperature(weather.temperature))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.panelForeground)
                        Text(weather.conditionDescription)
                            .font(.caption)
                            .foregroundStyle(Color.secondaryLabel)
                    }
                }
            } else {
                emptyText("No weather data")
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("Open Sonas") {
                openWindow(id: "main")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("Open Sonas")

            Spacer()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.secondaryLabel)
            .font(.caption)
        }
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Color.secondaryLabel)
    }

    /// Honours the Fahrenheit setting (the popover previously always showed raw Celsius).
    private func temperature(_ celsius: Double) -> String {
        TemperatureFormat.string(celsius: celsius, useFahrenheit: AppConfiguration.shared.useFahrenheit)
    }
}
