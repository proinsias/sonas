import SwiftUI

// MARK: - TVHeroPanel (clock + weather)

/// The glanceable centrepiece: a large clock with the current conditions beside it.
/// Selecting it opens the weather detail screen.
struct TVHeroPanel: View {
    let vm: WeatherViewModel
    let useFahrenheit: Bool

    var body: some View {
        HStack(alignment: .center, spacing: Layout.spacingL) {
            clock
            Spacer(minLength: Layout.spacingL)
            weather
        }
        .padding(.horizontal, Layout.panelPadding + Layout.spacingM)
        .padding(.vertical, Layout.panelPadding)
        .frame(maxWidth: .infinity)
        .background(Color.panelBackground)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Clock and weather")
    }

    private var clock: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: Layout.spacingXS) {
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.displayNumeral(size: 132))
                    .monospacedDigit()
                    .numericTransition(value: context.date.formatted(.dateTime.hour().minute()))
                    .foregroundStyle(Color.panelForeground)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.title3)
                    .foregroundStyle(Color.secondaryLabel)
            }
        }
    }

    @ViewBuilder
    private var weather: some View {
        if let snapshot = vm.snapshot {
            HStack(spacing: Layout.spacingL) {
                Image(systemName: snapshot.conditionSymbolName)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 84))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Layout.spacingXS) {
                    Text(TemperatureFormat.string(celsius: snapshot.temperature, useFahrenheit: useFahrenheit))
                        .font(.displayNumeral(size: 88))
                        .numericTransition(value: snapshot.temperature)
                        .foregroundStyle(Color.panelForeground)
                    Text(snapshot.conditionDescription)
                        .font(.callout)
                        .foregroundStyle(Color.secondaryLabel)
                        .lineLimit(1)
                    if let today = Self.today(in: vm.forecast, now: .now) {
                        let high = TemperatureFormat.string(
                            celsius: today.highTemperature,
                            useFahrenheit: useFahrenheit
                        )
                        let low = TemperatureFormat.string(celsius: today.lowTemperature, useFahrenheit: useFahrenheit)
                        Text("H \(high)  L \(low)")
                            .font(.callout)
                            .foregroundStyle(Color.secondaryLabel)
                    }
                    // Cached weather (offline start, or WeatherKit failing since) would otherwise read as current.
                    if vm.liveDataFailed, let lastUpdated = vm.lastUpdated {
                        Label {
                            Text("Updated \(lastUpdated.formatted(.relative(presentation: .named)))")
                        } icon: {
                            Image(systemName: Icon.offline)
                        }
                        .font(.timestamp)
                        .foregroundStyle(Color.errorRed)
                    }
                    // WeatherKit requires the Apple Weather mark wherever its data is shown; the full
                    // credits are on the weather detail screen this panel opens.
                    Text(AppLinks.appleWeatherMark)
                        .font(.caption2)
                        .foregroundStyle(Color.secondaryLabel)
                        .accessibilityLabel("Apple Weather")
                }
            }
        } else if vm.isLoading {
            ProgressView()
        } else if vm.error == .notConfigured {
            Label("Choose a home location in Weather", systemImage: Icon.location)
                .font(.callout)
                .foregroundStyle(Color.secondaryLabel)
        } else {
            Label("Weather unavailable", systemImage: vm.error == .networkUnavailable ? Icon.offline : Icon.error)
                .font(.callout)
                .foregroundStyle(Color.secondaryLabel)
        }
    }

    /// Today's forecast: the last day that has started by `now`, or nil when the forecast starts later.
    ///
    /// Not simply the first day: a cached forecast, or one kept while WeatherKit keeps failing, can start
    /// yesterday, and its first high and low would then be shown as today's.
    static func today(in forecast: [DayForecast], now: Date) -> DayForecast? {
        forecast.last { $0.date <= now }
    }
}

// MARK: - TVEventsPanel

struct TVEventsPanel: View {
    let events: [CalendarEvent]
    let isLoading: Bool
    let needsAuth: Bool
    let isFetchFailed: Bool
    let lastUpdated: Date?

    private static let maxRows = 3

    var body: some View {
        TVTile(
            title: "Calendar",
            icon: Icon.calendar,
            tint: AppSection.calendar.tint,
            staleSince: isFetchFailed ? lastUpdated : nil
        ) {
            if isLoading, events.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if needsAuth {
                TVPlaceholder(icon: Icon.connect, message: "Connect Google Calendar on your iPhone")
            } else if isFetchFailed, events.isEmpty {
                // Nothing loaded yet and the fetch failed: "Nothing scheduled" would read as a free day.
                TVPlaceholder(icon: Icon.offline, message: "Calendar unavailable")
            } else if events.isEmpty {
                TVPlaceholder(icon: "calendar.badge.checkmark", message: "Nothing scheduled")
            } else {
                VStack(alignment: .leading, spacing: Layout.spacingM) {
                    ForEach(events.prefix(Self.maxRows)) { event in
                        TVEventRow(event: event)
                    }
                    if events.count > Self.maxRows {
                        Text("+\(events.count - Self.maxRows) more")
                            .font(.timestamp)
                            .foregroundStyle(Color.secondaryLabel)
                            .numericTransition(value: events.count)
                    }
                }
            }
        }
    }
}

private struct TVEventRow: View {
    let event: CalendarEvent

    var body: some View {
        HStack(alignment: .top, spacing: Layout.spacingM) {
            Circle()
                .fill(event.calendarColorHex.map { Color(hex: $0) } ?? Color.accent)
                .frame(width: 14, height: 14)
                .padding(.top, 10)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.rowTitle)
                    .foregroundStyle(Color.panelForeground)
                    .lineLimit(1)
                Text(event.formattedDateRange)
                    .font(.rowDetail)
                    .foregroundStyle(Color.secondaryLabel)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(event.title), \(event.formattedDateRange)")
    }
}

// MARK: - TVLocationPanel

struct TVLocationPanel: View {
    let vm: LocationViewModel

    private static let maxRows = 3

    var body: some View {
        TVTile(title: "Family", icon: Icon.location, tint: AppSection.location.tint) {
            if vm.isLoading, vm.members.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if vm.members.isEmpty, let error = vm.error {
                // "iCloud Unavailable" or "Location Unavailable": sharing from the iPhone wouldn't help.
                TVPlaceholder(icon: Icon.locationUnavailable, message: error.title)
            } else if vm.members.isEmpty {
                TVPlaceholder(icon: Icon.locationUnavailable, message: "Share location from the Sonas iPhone app")
            } else {
                // Ages and staleness come from the clock, so redraw each minute even with no new location.
                TimelineView(.everyMinute) { _ in
                    VStack(alignment: .leading, spacing: Layout.spacingM) {
                        ForEach(vm.members.prefix(Self.maxRows)) { member in
                            HStack(spacing: Layout.spacingM) {
                                MemberAvatar(id: member.id, name: member.displayName, isStale: member.isStale, size: 56)
                                Text(member.displayName)
                                    .font(.rowTitle)
                                    .foregroundStyle(Color.panelForeground)
                                    .lineLimit(1)
                                Spacer(minLength: Layout.spacingS)
                                Text(member.location?.ageLabel ?? "Unavailable")
                                    .font(.rowDetail)
                                    .foregroundStyle(Color.secondaryLabel)
                                    .lineLimit(1)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(member.displayName): \(member.location?.ageLabel ?? "unavailable")")
                        }
                    }
                }
            }
        }
    }
}

// MARK: - TVNowPlayingPanel

struct TVNowPlayingPanel: View {
    let track: NowPlayingTrack?
    let isConnected: Bool
    let error: PanelError?
    /// The time of the last poll that worked, while the track shown is from it because the latest poll failed;
    /// otherwise nil. A wall display keeps the old track through a failure, so it says how old the track is.
    var staleSince: Date?

    /// What the tile (and the Now Playing screen) says when there is no track to show.
    static func statusText(isConnected: Bool, error: PanelError?) -> String {
        guard isConnected else { return "Connect Spotify in Sonas on your iPhone" }
        guard let error else { return "Nothing playing" }
        // A revoked grant is the only Now Playing error that retrying can't fix, and the Apple TV can't sign in
        // to Spotify itself, so it points at the iPhone.
        return error.isRetryable ? error.title : "Reconnect Spotify in Sonas on your iPhone"
    }

    var body: some View {
        HStack(spacing: Layout.spacingM) {
            artwork
            if let track {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.rowTitle)
                        .foregroundStyle(Color.panelForeground)
                        .lineLimit(1)
                    Text(track.artistName)
                        .font(.rowDetail)
                        .foregroundStyle(Color.secondaryLabel)
                        .lineLimit(1)
                    if let staleSince {
                        Label {
                            Text(staleSince, format: .relative(presentation: .named))
                        } icon: {
                            Image(systemName: Icon.offline)
                        }
                        .font(.timestamp)
                        .foregroundStyle(Color.errorRed)
                    }
                }
            } else {
                Text(Self.statusText(isConnected: isConnected, error: error))
                    .font(.rowDetail)
                    .foregroundStyle(Color.secondaryLabel)
            }
            Spacer(minLength: 0)
        }
        .padding(Layout.spacingM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.panelBackground)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        guard let track else { return Self.statusText(isConnected: isConnected, error: error) }
        let playing = "Now playing: \(track.title) by \(track.artistName)"
        guard let staleSince else { return playing }
        return "\(playing). Offline, last updated \(staleSince.formatted(.relative(presentation: .named)))"
    }

    private var artwork: some View {
        Group {
            if let url = track?.albumArtURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.divider
                }
            } else {
                ZStack {
                    Color.divider
                    Image(systemName: Icon.music).foregroundStyle(Color.accent)
                }
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityHidden(true)
    }
}
