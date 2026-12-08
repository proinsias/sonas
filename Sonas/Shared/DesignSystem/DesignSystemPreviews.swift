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
    ]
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
        PanelView(title: "Loaded", icon: Icon.calendar, lastUpdated: .now) {
            Text("Soccer practice").font(.rowTitle).foregroundStyle(Color.panelForeground)
        }
        PanelView(title: "Loading", icon: Icon.weather) {
            LoadingStateView(rows: 3)
        }
        PanelView(title: "Error", icon: Icon.tasks) {
            ErrorStateView(error: .networkUnavailable, onRetry: {})
        }
    }
    .padding(Layout.spacingL)
    .background(Color.dashboardBackground)
}
