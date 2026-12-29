import UIKit
import XCTest

/// UI Tests for iPadOS-specific layout and interaction.
@MainActor
final class IPadLayoutUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment = [
            "USE_MOCK_LOCATION": "1",
            "USE_MOCK_WEATHER": "1",
            "USE_MOCK_CALENDAR": "1",
            "USE_MOCK_TASKS": "1",
            "USE_MOCK_PHOTOS": "1",
            "USE_MOCK_JAM": "1"
        ]
    }

    // MARK: - US1: Expanded Multi-Panel Dashboard

    func testDashboardLayoutOniPad() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }

        app.launch()

        // Verify sidebar is visible (FR-011)
        let dashboardButton = app.buttons["Dashboard"]
        XCTAssertTrue(
            dashboardButton.waitForExistence(timeout: 5),
            "Sidebar 'Dashboard' button should be visible on iPad"
        )

        // Verify multiple panels are visible simultaneously (US1 / SC-001)
        XCTAssertTrue(app.otherElements["LocationPanel"].exists, "Location panel should be visible")
        XCTAssertTrue(app.otherElements["EventsPanel"].exists, "Events panel should be visible")
        XCTAssertTrue(app.otherElements["WeatherPanel"].exists, "Weather panel should be visible")
    }

    /// The mock services answer at once, so nothing visible proves a refresh ran; this checks that the
    /// button exists, taps, and that the pull gesture is accepted and leaves the dashboard intact.
    /// `DashboardRefreshTests` covers what a refresh loads.
    func testDashboardRefreshOniPad() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }

        app.launch()

        let refresh = app.buttons["Refresh"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 5), "The iPad dashboard should have a Refresh button")
        refresh.tap()

        let weather = app.otherElements["WeatherPanel"]
        XCTAssertTrue(weather.waitForExistence(timeout: 5), "Panels should still show after Refresh")

        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.2))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.8))
        start.press(forDuration: 0.1, thenDragTo: end)

        XCTAssertTrue(weather.waitForExistence(timeout: 5), "Panels should still show after pulling")
        XCTAssertTrue(refresh.exists, "Refresh button should still be there")
    }

    // MARK: - US2: Keyboard Navigation

    func testKeyboardShortcuts() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }

        app.launch()

        // Test Command+2 (Location)
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Family"].waitForExistence(timeout: 2), "Should navigate to Family via ⌘+2")

        // Test Command+1 (Dashboard). The Family section shows no "LocationPanel" (only the dashboard tags its
        // panels), so waiting for it proves ⌘+1 switched back rather than reading a stale screen.
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(
            app.otherElements["LocationPanel"].waitForExistence(timeout: 3),
            "Should navigate back to the dashboard via ⌘+1"
        )

        // Test Command+R (Refresh All). The refresh leaves nothing on screen to wait for, so this only checks the
        // app stays on the dashboard; AppSectionTests pins that the item is plain ⌘R, not Shift-⌘R.
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(app.otherElements["LocationPanel"].waitForExistence(timeout: 3))
    }

    // MARK: - US2.2: Context Menus (FR-006)

    func testContextMenus() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }

        app.launch()

        // Long press a family member to show context menu (simulates right-click/pointer context menu)
        // Note: In UI tests, press(forDuration:) triggers the context menu.
        let memberRow = app.staticTexts["Alice"].firstMatch
        XCTAssertTrue(memberRow.waitForExistence(timeout: 5))
        memberRow.press(forDuration: 2.0)

        XCTAssertTrue(
            app.buttons["Get Directions"].waitForExistence(timeout: 2),
            "Context menu 'Get Directions' should appear"
        )
        XCTAssertTrue(app.buttons["Open in Maps"].exists, "Context menu 'Open in Maps' should appear")
        XCTAssertTrue(app.buttons["Copy Location"].exists, "Context menu 'Copy Location' should appear")
    }

    // MARK: - US2.3: Calendar Event Context Menu (FR-006)

    func testCalendarEventContextMenu() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }

        app.launch()

        // Navigate to Calendar section
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(
            app.staticTexts["Calendar"].waitForExistence(timeout: 3),
            "Should navigate to Calendar section via ⌘+3"
        )

        // Long-press the first visible event row to trigger the context menu
        // Event rows are not list cells; each is one element labelled "<title>, <time range>".
        let firstEvent = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Family Dinner'"))
            .firstMatch
        XCTAssertTrue(firstEvent.waitForExistence(timeout: 5), "At least one event should be visible")
        firstEvent.press(forDuration: 2.0)

        XCTAssertTrue(
            app.buttons["Copy Event Title"].waitForExistence(timeout: 2),
            "Context menu 'Copy Event Title' should appear"
        )
        XCTAssertFalse(
            app.buttons["Add Reminder"].exists,
            "'Add Reminder' only opened Reminders, so the menu no longer offers it"
        )
    }

    // MARK: - US3: Multi-Window and Split View Support

    /// Verifies the app launches and remains stable in a configuration suitable for
    /// multi-window and Split View use. Full multi-window opening requires a physical
    /// iPad — see testMultiWindowSceneOpening below.
    func testSlideOverCompactFallback() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("Multi-window requires an iPad")
        }

        app.launch()

        // App must be stable and show primary content — a prerequisite for multi-window.
        XCTAssertTrue(
            app.otherElements["LocationPanel"].waitForExistence(timeout: 5),
            "App must render the dashboard before multi-window activation"
        )
    }

    /// T015 — Multi-window scene opening.
    ///
    /// Simulators expose only one window per app session. Run this test on a
    /// physical iPad (iPadOS 16+) to exercise the full multi-window flow:
    ///   1. Long-press the Sonas icon in the Dock → "Open New Window"
    ///   2. Confirm the second window shows a fully functional dashboard
    ///   3. Verify each window tracks its own selected section (SceneStorage)
    ///   4. Background both windows and re-foreground — no state loss expected
    func testMultiWindowSceneOpening() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("Multi-window requires an iPad")
        }
        #if targetEnvironment(simulator)
            throw XCTSkip(
                "T015: Multi-window scene opening requires a physical iPad. " +
                    "iOS Simulator supports only one window per app. " +
                    "To verify manually: long-press the Sonas icon in the Dock and choose " +
                    "\"Open New Window\"; confirm the second window renders a stable dashboard."
            )
        #else
            app.launch()

            XCTAssertTrue(
                app.otherElements["LocationPanel"].waitForExistence(timeout: 5),
                "Primary window must show dashboard before opening a second window"
            )

            // Navigate to a non-default section so SceneStorage isolation is observable.
            app.typeKey("2", modifierFlags: .command)
            XCTAssertTrue(app.staticTexts["Family"].waitForExistence(timeout: 3))

            // Activate a second instance of the app (second scene).
            // On a physical device this corresponds to the OS opening a new UIWindowScene.
            let secondWindow = XCUIApplication()
            secondWindow.activate()

            XCTAssertEqual(
                secondWindow.state,
                .runningForeground,
                "App must be in foreground after second window activation"
            )
            XCTAssertTrue(
                secondWindow.otherElements["LocationPanel"].waitForExistence(timeout: 5),
                "Second window must render a functional dashboard independently of the first"
            )
        #endif
    }

    // MARK: - US4: Stage Manager Compatibility

    /// Verifies the app launches and remains stable — a prerequisite for Stage Manager
    /// resize testing. The minimum window size (320×400 pt) is enforced by
    /// IPadSceneDelegate; full resize verification requires a physical M1+ iPad.
    func testStageManagerReadiness() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("Stage Manager requires an iPad")
        }

        app.launch()

        XCTAssertTrue(
            app.otherElements["LocationPanel"].waitForExistence(timeout: 5),
            "App must render the dashboard stably before Stage Manager resize"
        )

        // Navigate between sections to confirm no state corruption at launch.
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Family"].waitForExistence(timeout: 3))
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.otherElements["LocationPanel"].waitForExistence(timeout: 3))
    }

    /// T018 — Stage Manager window resize.
    ///
    /// Stage Manager is not automatable via XCTest on the simulator. Run this test
    /// on a physical M1+ iPad with iPadOS 16+ and Stage Manager enabled:
    ///   1. Open Sonas in Stage Manager — window appears in the center of the screen
    ///   2. Drag the resize handle to the minimum supported size (320×400 pt per IPadSceneDelegate)
    ///      — confirm no content overflow, no crash, all panels remain functional
    ///   3. Drag to maximum available size — confirm multi-column layout fills the window
    ///   4. Switch to another app and return to Sonas — confirm no data loss or blank state
    ///   5. Repeat resize cycle twice more — confirm the app remains stable across multiple resizes
    func testStageManagerWindowResize() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("Stage Manager requires an iPad")
        }
        #if targetEnvironment(simulator)
            throw XCTSkip(
                "T018: Stage Manager window resize requires a physical M1+ iPad with iPadOS 16+ " +
                    "and Stage Manager enabled — not automatable in the iOS Simulator. " +
                    "To verify manually: enable Stage Manager in Control Centre, open Sonas, " +
                    "drag the resize handle to minimum (320×400 pt) and maximum size, " +
                    "background and re-foreground the app, then confirm no crashes and no data loss."
            )
        #else
            app.launch()

            XCTAssertTrue(
                app.otherElements["LocationPanel"].waitForExistence(timeout: 5),
                "App must show the dashboard before Stage Manager resize"
            )

            // Background Sonas and return to verify foreground restoration without data loss.
            XCUIDevice.shared.press(.home)
            // Allow the system to complete the backgrounding animation.
            Thread.sleep(forTimeInterval: 1.0)
            app.activate()

            XCTAssertTrue(
                app.otherElements["LocationPanel"].waitForExistence(timeout: 5),
                "App must restore dashboard content after foregrounding from Stage Manager"
            )
            XCTAssertEqual(
                app.state,
                .runningForeground,
                "App must be in the foreground after Stage Manager re-activation"
            )
        #endif
    }

    // MARK: - US5: Navigation Patterns

    func testSidebarToggle() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            throw XCTSkip("This test requires an iPad simulator")
        }

        app.launch()

        // NavigationSplitView shows a sidebar toggle on iPad. Assert it rather than skipping the check when it is
        // missing, so a lost toggle fails the test instead of passing it with nothing checked.
        // Older iPadOS releases gave the system toggle the identifier "ToggleSidebar"; current ones only label it
        // ("Hide Sidebar" / "Show Sidebar"), and the first CI run on iPadOS 26 found no button by that identifier.
        let sidebarToggle = app.buttons.matching(
            NSPredicate(format: "identifier == 'ToggleSidebar' OR label CONTAINS[c] 'sidebar'")
        ).firstMatch
        XCTAssertTrue(sidebarToggle.waitForExistence(timeout: 5), "The iPad sidebar should have a toggle button")
        sidebarToggle.tap()
        // The detail column keeps the dashboard whether the sidebar hides or slides over it.
        XCTAssertTrue(app.otherElements["LocationPanel"].waitForExistence(timeout: 3))
    }
}
