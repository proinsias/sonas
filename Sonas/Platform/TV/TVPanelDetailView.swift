import SwiftUI

// MARK: - TVPanelDetailView (T020)

struct TVPanelDetailView: View {
    let section: AppSection
    let shell: TVShell

    var body: some View {
        Group {
            switch section {
            case .weather:
                TVWeatherDetailView(vm: shell.weatherVM)
                    .navigationTitle("Weather")
            case .calendar:
                TVCalendarDetailView(
                    events: shell.calendarEvents,
                    isLoading: shell.isCalendarLoading,
                    needsAuth: shell.calendarNeedsAuth,
                    isFetchFailed: shell.calendarFetchFailed,
                    lastUpdated: shell.calendarLastUpdated
                )
                .navigationTitle("Calendar")
                .accessibilityIdentifier("CalendarDetailView")
            case .location:
                TVLocationDetailView(vm: shell.locationVM)
                    .navigationTitle("Family")
                    .accessibilityIdentifier("LocationDetailView")
            case .photos:
                TVPhotoDetailView(vm: shell.photoVM)
                    .navigationTitle("Photos")
                    .accessibilityIdentifier("PhotoDetailView")
            case .nowPlaying:
                TVNowPlayingDetailView(
                    track: shell.nowPlayingVM.track,
                    isConnected: shell.nowPlayingVM.isConnected,
                    error: shell.nowPlayingVM.error,
                    jamLink: shell.nowPlayingVM.jamLink
                )
                    .navigationTitle("Now Playing")
                    .accessibilityIdentifier("NowPlayingDetailView")
            case .tasks:
                TVTasksDetailView(vm: shell.tasksVM)
                    .navigationTitle("Tasks")
                    .accessibilityIdentifier("TasksDetailView")
            case .settings, .dashboard:
                EmptyView()
            }
        }
        .foregroundStyle(Color.panelForeground)
        .background(Color.dashboardBackground.ignoresSafeArea())
    }
}

// MARK: - Weather Detail (T021)

private struct TVWeatherDetailView: View {
    let vm: WeatherViewModel
    @State private var isSearching = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 48) {
                if let snapshot = vm.snapshot {
                    currentConditions(snapshot)
                    if !vm.forecast.isEmpty {
                        Divider()
                        forecastStrip(vm.forecast)
                    }
                    // Required credits for WeatherKit and Open-Meteo.
                    WeatherAttributionView(showsAirQualityCredit: snapshot.airQualityIndex != nil)
                } else if vm.isLoading {
                    ProgressView("Loading weather…")
                        .frame(maxWidth: .infinity, minHeight: 200)
                } else if vm.error == .notConfigured {
                    setUpPrompt
                } else {
                    Text("Weather unavailable")
                        .font(.title2)
                        .foregroundStyle(Color.secondaryLabel)
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(60)
        }
        .accessibilityIdentifier("WeatherDetailView")
        .sheet(isPresented: $isSearching) {
            LocationSearchView { place in
                AppConfiguration.shared.setHome(place)
                isSearching = false
                Task { await vm.refresh() }
            }
        }
    }

    /// Set it once on the iPhone and it syncs here; searching on the TV works too.
    private var setUpPrompt: some View {
        VStack(spacing: 24) {
            Text("No home location yet")
                .font(.title2)
                .foregroundStyle(Color.secondaryLabel)
            Text("Set it in Sonas on your iPhone, or search for it here.")
                .font(.callout)
                .foregroundStyle(Color.secondaryLabel)
            Button("Set Home Location") { isSearching = true }
                .accessibilityIdentifier("SetHomeLocationButton")
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private func currentConditions(_ snapshot: WeatherSnapshot) -> some View {
        HStack(alignment: .top, spacing: 60) {
            TVWeatherCurrentView(snapshot: snapshot)
            Spacer()
            TVWeatherConditionsPanel(snapshot: snapshot)
        }
    }

    private func forecastStrip(_ days: [DayForecast]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("7-Day Forecast")
                .font(.title2)
                .fontWeight(.semibold)
            HStack(spacing: 0) {
                ForEach(days.prefix(7)) { day in
                    TVForecastDayView(day: day)
                }
            }
        }
    }
}

private struct TVWeatherCurrentView: View {
    let snapshot: WeatherSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(TemperatureFormat.string(
                    celsius: snapshot.temperature,
                    useFahrenheit: AppConfiguration.shared.useFahrenheit
                ))
                .font(.displayNumeral(size: 96))
                Image(systemName: snapshot.conditionSymbolName)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 48))
                    .accessibilityHidden(true)
            }
            Text(snapshot.conditionDescription)
                .font(.title2)
                .foregroundStyle(Color.secondaryLabel)
            let feelsLike = TemperatureFormat.string(
                celsius: snapshot.feelsLike,
                useFahrenheit: AppConfiguration.shared.useFahrenheit
            )
            Text("Feels like \(feelsLike)")
                .font(.headline)
                .foregroundStyle(Color.secondaryLabel)
        }
    }
}

private struct TVWeatherConditionsPanel: View {
    let snapshot: WeatherSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            TVWeatherMetric(
                icon: "humidity",
                label: "Humidity",
                value: WeatherFormat.percent(snapshot.humidity)
            )
            TVWeatherMetric(
                icon: "wind",
                label: "Wind",
                value: WeatherFormat.wind(kilometersPerHour: snapshot.windSpeed, compass: snapshot.windCompassLabel)
            )
            TVWeatherMetric(
                icon: "gauge",
                label: "Pressure",
                value: WeatherFormat.pressure(hectopascals: snapshot.pressure)
                    + " · \(snapshot.pressureTrend.rawValue)"
            )
            TVWeatherMetric(
                icon: "sunrise.fill",
                label: "Sunrise",
                value: snapshot.sunriseTime.formatted(.dateTime.hour().minute())
            )
            TVWeatherMetric(
                icon: "sunset.fill",
                label: "Sunset",
                value: snapshot.sunsetTime.formatted(.dateTime.hour().minute())
            )
        }
    }
}

private struct TVWeatherMetric: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .frame(width: 28)
                .foregroundStyle(Color.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.rowDetail)
                    .foregroundStyle(Color.secondaryLabel)
                Text(value)
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
        }
    }
}

private struct TVForecastDayView: View {
    let day: DayForecast

    var body: some View {
        VStack(spacing: 10) {
            Text(day.date.formatted(.dateTime.weekday(.abbreviated)))
                .font(.headline)
                .foregroundStyle(Color.secondaryLabel)
            Image(systemName: day.conditionSymbolName)
                .font(.title)
                .foregroundStyle(Color.accent)
            Text(TemperatureFormat.string(
                celsius: day.highTemperature,
                useFahrenheit: AppConfiguration.shared.useFahrenheit
            ))
            .font(.title2)
            .fontWeight(.medium)
            Text(TemperatureFormat.string(
                celsius: day.lowTemperature,
                useFahrenheit: AppConfiguration.shared.useFahrenheit
            ))
            .font(.headline)
            .foregroundStyle(Color.secondaryLabel)
            if day.precipitationChance > 0.1 {
                Text("\(Int(day.precipitationChance * 100))%")
                    .font(.rowDetail)
                    .foregroundStyle(Color.infoBadge)
            } else {
                Text(" ")
                    .font(.rowDetail)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }
}

// MARK: - Calendar Detail (T022)

private struct TVCalendarDetailView: View {
    let events: [CalendarEvent]
    let isLoading: Bool
    let needsAuth: Bool
    /// The last fetch failed: with no events that's "unavailable", not a free day; with events they're stale.
    let isFetchFailed: Bool
    let lastUpdated: Date?

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading events…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if needsAuth {
                connectInstructions
            } else if isFetchFailed, events.isEmpty {
                ContentUnavailableView(
                    "Calendar Unavailable",
                    systemImage: Icon.offline,
                    description: Text("Sonas couldn't load your events and will keep trying.")
                )
            } else if events.isEmpty {
                ContentUnavailableView("Nothing Coming Up", systemImage: "calendar.badge.checkmark")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if isFetchFailed, let lastUpdated {
                            staleNotice(since: lastUpdated)
                        }
                        ForEach(events) { event in
                            TVCalendarEventRow(event: event)
                                .tvFocusableRow()
                        }
                    }
                    .padding(60)
                }
            }
        }
    }
}

private extension TVCalendarDetailView {
    /// Says the list is from an earlier fetch, as the home tile's offline badge does.
    func staleNotice(since lastUpdated: Date) -> some View {
        Label {
            Text("Offline, last updated \(lastUpdated.formatted(.relative(presentation: .named)))")
        } icon: {
            Image(systemName: Icon.offline)
        }
        .font(.callout)
        .foregroundStyle(Color.errorRed)
        .padding(.bottom, 8)
    }

    /// Apple TV can't sign in to Google (Google's TV sign-in flow doesn't offer the Calendar
    /// scope), so the phone does it and the TV picks the credential up from iCloud Keychain.
    var connectInstructions: some View {
        ContentUnavailableView {
            Label("Connect Google Calendar", systemImage: Icon.connect)
        } description: {
            Text(
                "Open Sonas on your iPhone or Mac, go to Settings and connect Google Calendar. "
                    + "This Apple TV picks it up automatically through iCloud Keychain "
                    + "(same Apple ID, iCloud Keychain turned on)."
            )
        }
        .accessibilityIdentifier("CalendarConnectInstructions")
    }
}

private struct TVCalendarEventRow: View {
    let event: CalendarEvent

    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .trailing, spacing: 4) {
                Text(event.startDate.formatted(.dateTime.weekday(.abbreviated).month().day()))
                    .font(.headline)
                    .foregroundStyle(Color.secondaryLabel)
                Text(event.formattedTime)
                    .font(.subheadline)
                    .foregroundStyle(Color.accent)
            }
            .frame(width: 160, alignment: .trailing)

            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.title3)
                    .fontWeight(.medium)
                    .lineLimit(2)
                if !event.calendarName.isEmpty {
                    Text(event.calendarName)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondaryLabel)
                }
                if !event.attendees.isEmpty {
                    Text(event.attendees.prefix(3).joined(separator: ", "))
                        .font(.rowDetail)
                        .foregroundStyle(Color.secondaryLabel)
                }
            }
            Spacer()
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 24)
        .background(Color.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
