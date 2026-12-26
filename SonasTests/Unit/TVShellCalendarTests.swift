import Foundation
@testable import Sonas
import Testing

// MARK: - TVShellCalendarTests

/// The Apple TV's calendar: when the refresh loop fetches it, and what a failed fetch leaves on screen.
@MainActor
@Suite("Apple TV calendar refresh")
struct TVShellCalendarTests {
    private static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    // MARK: Refresh cadence

    @Test
    func `given the calendar never loaded when the loop ticks then it fetches`() {
        #expect(TVShell.isCalendarDue(lastUpdated: nil, now: Self.now))
    }

    @Test
    func `given the calendar loaded a minute ago when the loop ticks then it waits`() {
        let lastUpdated = Self.now.addingTimeInterval(-60)
        #expect(!TVShell.isCalendarDue(lastUpdated: lastUpdated, now: Self.now))
    }

    @Test
    func `given the calendar loaded five minutes ago when the loop ticks then it fetches`() {
        let lastUpdated = Self.now.addingTimeInterval(-TVShell.calendarRefreshInterval)
        #expect(TVShell.isCalendarDue(lastUpdated: lastUpdated, now: Self.now))
    }

    @Test
    func `given the apple tv slept overnight when the first tick runs then the calendar is fetched`() {
        // Ticks count minutes awake, not minutes passed: a tick counter could leave last night's list up.
        let lastUpdated = Self.now.addingTimeInterval(-8 * 3600)
        #expect(TVShell.isCalendarDue(lastUpdated: lastUpdated, now: Self.now))
    }
}
