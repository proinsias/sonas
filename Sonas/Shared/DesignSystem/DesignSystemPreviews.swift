import SwiftUI

// MARK: - Design system previews

// Visual reference for the palette, type scale and panel chrome. Open this file in Xcode's
// canvas to check changes to the design system on every platform without running the app.

#Preview("Palette") {
    let swatches: [(String, Color)] = [
        ("panelBackground", .panelBackground), ("panelForeground", .panelForeground),
        ("accent", .accent), ("secondaryLabel", .secondaryLabel),
        ("errorRed", .errorRed), ("successGreen", .successGreen),
        ("infoBadge", .infoBadge), ("divider", .divider)
    ] + Palette.sectionTints.map { ($0.name, Color(theme: $0.theme)) }
    ScrollView {
        VStack(alignment: .leading, spacing: Layout.spacingS) {
            ForEach(swatches, id: \.0) { name, color in
                HStack {
                    RoundedRectangle(cornerRadius: 6).fill(color).frame(width: 48, height: 32)
                    Text(name).font(.rowTitle).foregroundStyle(Color.panelForeground)
                }
            }
        }
        .padding(Layout.spacingL)
    }
    .background(Color.dashboardBackground)
}

#Preview("Type scale") {
    VStack(alignment: .leading, spacing: Layout.spacingS) {
        Text("Panel title").font(.panelTitle)
        Text("9:41").font(.displayNumeral(size: 54))
        Text("72°").font(.dataLarge)
        Text("Partly cloudy").font(.dataMedium)
        Text("Feels like 19°").font(.dataSmall)
        Text("Event title").font(.rowTitle)
        Text("Tomorrow, 9:00 AM").font(.rowDetail)
        Text("Updated 2 min ago").font(.timestamp)
    }
    .foregroundStyle(Color.panelForeground)
    .padding(Layout.spacingL)
    .background(Color.dashboardBackground)
}

#Preview("Panel states") {
    VStack(spacing: Layout.gridSpacing) {
        PanelView(title: "Loaded", icon: Icon.calendar, tint: .tintCalendar, lastUpdated: .now) {
            Text("Soccer practice").font(.rowTitle).foregroundStyle(Color.panelForeground)
        }
        PanelView(title: "Loading", icon: Icon.weather, tint: .tintWeather) {
            VStack(alignment: .leading, spacing: Layout.spacingS) {
                Text("Partly cloudy").font(.dataMedium)
                Text("Feels like 19°").font(.dataSmall)
            }
            .foregroundStyle(Color.panelForeground)
            .skeleton(panelName: "Weather")
        }
        PanelView(title: "Error", icon: Icon.tasks, tint: .tintTasks) {
            ErrorStateView(error: .networkUnavailable) {}
        }
        PanelView(title: "Empty", icon: Icon.music, tint: .tintJam) {
            EmptyStateView("Connect Spotify", systemImage: Icon.connect, message: "See what's playing on Spotify.") {
                Button("Connect") {}.sonasProminentButton()
            }
        }
    }
    .padding(Layout.spacingL)
    .background(Color.dashboardBackground)
}

#Preview("Empty state, expanded") {
    EmptyStateView("Nothing Scheduled", systemImage: "calendar.badge.checkmark", message: "Nothing in 48 hours.") {
        Button("Refresh") {}.sonasSecondaryButton()
    }
    .environment(\.panelDensity, .expanded)
    .background(Color.dashboardBackground)
}
