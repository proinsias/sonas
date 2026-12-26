import SwiftUI

// MARK: - WatchDashboardView (T078)

/// Three vertical pages, swiped with the Digital Crown: Now (weather, next event, small time), Family, Next event.
/// Each page is readable at a glance; the Family page scrolls when there are more members than fit.
struct WatchDashboardView: View {
    let snapshot: WatchSnapshot?

    var body: some View {
        TabView {
            nowPage
            familyPage
            eventPage
        }
        .tabViewStyle(.verticalPage)
    }

    // MARK: Pages

    private var nowPage: some View {
        VStack(spacing: 6) {
            if let snapshot, let weather = snapshot.weather {
                let temperature = TemperatureFormat.string(
                    celsius: weather.temperatureCelsius,
                    useFahrenheit: snapshot.useFahrenheit
                )
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: weather.symbolName)
                            .symbolRenderingMode(.multicolor)
                            .font(.title2)
                            .accessibilityHidden(true)
                        Text(temperature)
                            .font(.displayNumeral(size: 44))
                            .numericTransition(value: weather.temperatureCelsius)
                            .foregroundStyle(Color.panelForeground)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                    }
                    Text(weather.conditionDescription)
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryLabel)
                        .lineLimit(1)
                    // WeatherKit requires the Apple Weather mark wherever its data is shown.
                    Text(AppLinks.appleWeatherMark)
                        .font(.caption2)
                        .foregroundStyle(Color.secondaryLabel)
                        .accessibilityLabel("Apple Weather")
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(weather.conditionDescription), \(temperature)")
            }

            if let event = snapshot?.upcomingEvent() {
                VStack(spacing: 0) {
                    Text(event.title)
                        .font(.headline)
                        .foregroundStyle(Color.panelForeground)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(eventTime(event))
                        .font(.footnote)
                        .foregroundStyle(Color.accent)
                }
                .accessibilityElement(children: .combine)
            }

            // The watch face already shows the time; keep a small one so the page still tells it.
            TimelineView(.everyMinute) { context in
                Text(context.date, format: .dateTime.weekday(.abbreviated).hour().minute())
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Color.secondaryLabel)
            }
            freshnessFooter
        }
        .containerBackground(Color.dashboardBackground.gradient, for: .tabView)
    }

    private var familyPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                pageTitle("Family", icon: Icon.location)
                if let members = snapshot?.members, !members.isEmpty {
                    ForEach(members) { member in
                        memberRow(member)
                    }
                } else {
                    emptyText("No locations yet")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .containerBackground(Color.dashboardBackground.gradient, for: .tabView)
    }

    private var eventPage: some View {
        VStack(alignment: .leading, spacing: 6) {
            pageTitle("Next up", icon: Icon.calendar)
            if let event = snapshot?.upcomingEvent() {
                Text(event.title)
                    .font(.headline)
                    .foregroundStyle(Color.panelForeground)
                    .lineLimit(3)
                Text(eventTime(event))
                    .font(.subheadline)
                    .foregroundStyle(Color.accent)
            } else {
                emptyText("Nothing scheduled")
            }
            Spacer(minLength: 0)
        }
        .containerBackground(Color.dashboardBackground.gradient, for: .tabView)
        .accessibilityElement(children: .combine)
    }

    // MARK: Pieces

    private func pageTitle(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.secondaryLabel)
    }

    private func memberRow(_ member: WatchSnapshot.Member) -> some View {
        let stale = member.isStale()
        return HStack(spacing: 6) {
            MemberAvatar(id: member.id, name: member.name, isStale: stale, size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(member.name)
                    .font(.headline)
                    .foregroundStyle(Color.panelForeground)
                    .lineLimit(1)
                Text(stale ? "Last seen \(lastSeen(member))" : (member.placeName ?? "Unknown"))
                    .font(.caption2)
                    .foregroundStyle(Color.secondaryLabel)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func lastSeen(_ member: WatchSnapshot.Member) -> String {
        member.recordedAt?.formatted(.relative(presentation: .named)) ?? "never"
    }

    private func eventTime(_ event: WatchSnapshot.Event) -> String {
        if event.isAllDay { return event.start.formatted(.dateTime.weekday(.wide)) + ", all day" }
        return event.start.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    private func emptyText(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color.secondaryLabel)
    }

    /// Shows how old the data is, or how to get data if there is none.
    @ViewBuilder
    private var freshnessFooter: some View {
        if let snapshot {
            // The older of the calendar and weather times, as `freshness()` judges it.
            let since = snapshot.oldestUpdate.formatted(.relative(presentation: .named))
            switch snapshot.freshness() {
            case .current:
                EmptyView()
            case .aging:
                // A stale snapshot is normal on a watch; keep it quiet.
                Text("Updated \(since)")
                    .font(.caption2)
                    .foregroundStyle(Color.secondaryLabel)
            case .old:
                Label("Updated \(since)", systemImage: Icon.offline)
                    .font(.caption2)
                    .foregroundStyle(Color.errorRed)
            }
        } else {
            Text("Open Sonas on your iPhone to sync")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.secondaryLabel)
        }
    }
}

#Preview("Watch — with data") {
    WatchDashboardView(
        snapshot: WatchSnapshot(
            members: [
                .init(id: "1", name: "Alice", placeName: "Home", recordedAt: .now),
                .init(id: "2", name: "Bob", placeName: "School", recordedAt: .now.addingTimeInterval(-3600))
            ],
            nextEvent: .init(
                title: "Soccer practice",
                start: .now.addingTimeInterval(5400),
                end: .now.addingTimeInterval(9000),
                isAllDay: false
            ),
            weather: .init(temperatureCelsius: 21, symbolName: "cloud.sun.fill", conditionDescription: "Partly cloudy"),
            useFahrenheit: false,
            updatedAt: .now
        )
    )
}

#Preview("Watch — no data") {
    WatchDashboardView(snapshot: nil)
}
