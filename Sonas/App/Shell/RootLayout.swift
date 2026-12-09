import SwiftUI

// MARK: - RootLayout

/// Which navigation container `SonasRootView` shows.
enum RootLayout: Equatable {
    /// Sidebar of sections plus a detail column (`SonasShell`): full-screen iPad and Mac.
    case split
    /// One `NavigationStack` with the dashboard at its root (`DashboardView`): iPhone in either
    /// orientation, and iPad windows that are compact in either direction.
    case stack

    /// Split only when width and height are both regular. An iPhone Plus or Pro Max in landscape is
    /// regular width but compact height, so it keeps the phone stack instead of swapping in the
    /// sidebar.
    init(horizontal: UserInterfaceSizeClass?, vertical: UserInterfaceSizeClass?) {
        self = horizontal == .regular && vertical == .regular ? .split : .stack
    }

    /// The phone stack's path for the selected section, so a section chosen in the sidebar is still
    /// showing when a window crosses into the stack layout. A panel section is pushed on top of the
    /// dashboard; the dashboard itself, and Settings (a sheet on the phone), are the bare root.
    static func stackPath(for selection: AppSection?) -> [AppSection] {
        switch selection {
        case nil, .dashboard, .settings: []
        case let .some(section): [section]
        }
    }

    /// The selected section for a phone stack path: the screen on top, or the dashboard at the root.
    static func selection(forStackPath path: [AppSection]) -> AppSection {
        path.last ?? .dashboard
    }
}
