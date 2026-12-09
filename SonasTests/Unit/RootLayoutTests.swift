@testable import Sonas
import SwiftUI
import Testing

// MARK: - RootLayoutTests

@Suite("Root layout")
struct RootLayoutTests {
    @Test(arguments: [
        (UserInterfaceSizeClass?.some(.regular), UserInterfaceSizeClass?.some(.regular), RootLayout.split),
        (.regular, .compact, .stack), // iPhone Plus / Pro Max landscape
        (.compact, .regular, .stack), // iPhone portrait, narrow iPad window
        (.compact, .compact, .stack), // smaller iPhone landscape
        (nil, nil, .stack)
    ])
    func `layout is split only when both size classes are regular`(
        horizontal: UserInterfaceSizeClass?,
        vertical: UserInterfaceSizeClass?,
        expected: RootLayout
    ) {
        #expect(RootLayout(horizontal: horizontal, vertical: vertical) == expected)
    }

    @Test(arguments: [
        (AppSection?.none, [AppSection]()),
        (.dashboard, []),
        (.settings, []),
        (.calendar, [.calendar]),
        (.nowPlaying, [.nowPlaying])
    ])
    func `selected section maps to the phone stack path`(selection: AppSection?, expected: [AppSection]) {
        #expect(RootLayout.stackPath(for: selection) == expected)
    }

    @Test(arguments: [
        ([AppSection](), AppSection.dashboard),
        ([.weather], .weather)
    ])
    func `phone stack path maps back to the selected section`(path: [AppSection], expected: AppSection) {
        #expect(RootLayout.selection(forStackPath: path) == expected)
    }
}
