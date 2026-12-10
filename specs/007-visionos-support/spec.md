# Feature Specification: visionOS Support

**Feature Branch**: `007-visionos-support` (no branch created; work goes to `main`)  
**Created**: 2026-12-09  
**Status**: Draft  
**Input**: User description: "visionOS support. Sonas runs as a native app on Apple Vision Pro, as a family dashboard in
a window (and optionally an ornament or volume), showing the same panels as the iPad and Mac apps: weather, calendar,
tasks, family locations, photos and now playing. It should feel native to the platform (windows, glass materials, eye
and hand input, comfortable text sizes and depth), not a stretched iPad layout. The owner has no Apple Vision Pro and no
paid developer account. visionOS has a simulator in Xcode, so the spec must say what can be verified in the simulator
and what needs a real headset, and whether the existing iPad app running unchanged in Designed for iPad mode is an
acceptable first step. Never log names or places."

## User Scenarios & Testing _(mandatory)_

### User Story 1 - Sonas Runs on Vision Pro as It Is (Priority: P1)

A person with an Apple Vision Pro opens the existing Sonas app, which appears as a floating window showing the iPad
layout. All the panels work: weather, calendar, tasks, family locations, photos and now playing. This is the baseline:
it needs no new app, only confirmation that the iPad app behaves on Vision Pro and a clear list of what does not.

**Why this priority**: It is the cheapest path to having Sonas on the headset at all, and it can be tried in the
simulator today. It also finds out which parts of the iPad app Vision Pro does not support, which decides how much of
the native work is needed.

**Independent Test**: Run the existing iPad app in the visionOS simulator and walk every panel. Each panel loads, shows
mock data, and can be used with the simulated look-and-tap input. Anything that fails is listed.

**Acceptance Scenarios**:

1. **Given** the iPad app on a Vision Pro (simulator), **When** it is opened, **Then** it appears as a window and shows
   the dashboard with all six panels.
2. **Given** a panel uses a feature the headset lacks (for example a camera or a sensor), **When** that panel opens,
   **Then** it shows a clear message and the rest of the app keeps working.
3. **Given** the window is resized by the user, **When** it changes size, **Then** the layout adapts without cut-off
   text or overlapping panels.
4. **Given** the dashboard is open, **When** panels refresh with unchanged data, **Then** nothing on screen moves,
   reloads or loses its scroll position.

---

### User Story 2 - A Dashboard Made for the Headset (Priority: P2)

Sonas opens as a native window that looks like it belongs on Vision Pro: glass-like background that shows the room
behind it, panels arranged for a window that floats at arm's length, large comfortable text, and spacing that suits
looking and pinching. The layout is not the iPad layout stretched.

**Why this priority**: This is the point of the feature (a native feel), but it depends on Story 1 showing what works.
The value is in comfort and polish, not in new capability.

**Independent Test**: In the simulator, open the native window and confirm each panel uses the platform's materials and
text sizes, all content is visible at the default window size, and nothing needs the keyboard.

**Acceptance Scenarios**:

1. **Given** the native app is opened, **When** the window appears, **Then** it uses the platform's glass material and
   standard window controls, and the panels are readable at the default window size.
2. **Given** text size is changed in system settings, **When** the window is shown, **Then** all text scales and none is
   cut off.
3. **Given** the dashboard is shown, **When** the user looks at a panel and pinches, **Then** it opens its detail view,
   and the same gesture goes back.
4. **Given** a very bright or very dark room, **When** the window is shown, **Then** text keeps enough contrast to read.

---

### User Story 3 - Looking and Tapping Comfortably (Priority: P3)

Every control is easy to target with the eyes and activate with a pinch: large targets with clear highlights when looked
at, generous spacing, no tiny close buttons, and no controls placed at the edges where they are hard to reach.

**Why this priority**: This is about comfort and accuracy during real use. It is mostly verified with a real headset,
but sizes and highlights can be checked in the simulator first.

**Independent Test**: In the simulator, confirm that every interactive element meets the target size, shows a highlight
when hovered, and has an accessibility label. A person with a real headset confirms the comfort.

**Acceptance Scenarios**:

1. **Given** any button or row, **When** it is looked at (hovered in the simulator), **Then** it shows a clear
   highlight.
2. **Given** a list of tasks, **When** the user pinches a row, **Then** it toggles reliably, without activating the
   neighbouring row.
3. **Given** a control needs text entry (for example connecting a Todoist account), **When** it is used, **Then** it
   uses the system keyboard or dictation and never a custom input.

---

### User Story 4 - A Quick-Glance Ornament (Priority: P3, optional)

A small ornament attached to the edge of the window shows the most important things at a glance (next event, who is on
their way home) so a person need not open a panel. It is optional: the app works without it.

**Why this priority**: It suits the platform and is cheap if the native window exists, but it is a nicety. A volume (a
3D object) is out of scope because Sonas has nothing meaningful to show in three dimensions.

**Independent Test**: In the simulator, confirm the ornament shows the two items from mock data, updates when they
change, and that hiding it leaves the window unchanged.

**Acceptance Scenarios**:

1. **Given** the ornament is shown, **When** an event is close or someone is on their way, **Then** it says so in one
   line each.
2. **Given** the ornament is hidden, **When** the window is used, **Then** nothing else changes.

---

### Edge Cases

- Windows opened on several Vision Pro devices by one household: each shows its own data and settings.
- The app opens while the headset is in a dark room, a bright room, or while the user is moving: text stays readable.
- A feature not available on visionOS (camera, some sensors, background location): the panel that depends on it says so,
  and nothing else is affected.
- The user opens Sonas alongside other windows: the app does not demand the full space or an immersive mode.
- Family locations are hidden by another person (feature 005): shown as "Location unavailable", exactly as elsewhere.
- Photos from the shared album are large: they load progressively and never block the window.
- The window is moved far away or very close: layout still works across the supported window sizes.
- Sign-in flows (Google, Todoist, Spotify) need a web view or keyboard: they use the system's own sign-in surface.
- The headset is not signed in to iCloud: sharing-dependent panels say so and everything else works.

## Requirements _(mandatory)_

### Functional Requirements

**Baseline**

- **FR-001**: The existing iPad app MUST run on Vision Pro, show the dashboard with all six panels, and handle the
  absence of any unsupported feature without crashing.
- **FR-002**: Each feature unavailable on Vision Pro MUST be identified, and the panel that depends on it MUST show a
  clear message instead of an error or an empty state.

**Native app**

- **FR-003**: A native visionOS app MUST show the dashboard in a standard window with the platform's glass material and
  window controls.
- **FR-004**: The window MUST show weather, calendar, tasks, family locations, photos and now playing, with the same
  data and behaviour as on iPad and Mac.
- **FR-005**: The layout MUST adapt to window size and MUST NOT be the iPad layout stretched.
- **FR-006**: All text MUST scale with the system text size and stay readable against any background the room provides.
- **FR-007**: The app MUST NOT require an immersive space or take over the whole room.

**Input and comfort**

- **FR-008**: Every interactive element MUST meet the platform's minimum target size, show a highlight when looked at,
  and have an accessibility label.
- **FR-009**: No control MUST require a gesture other than look and pinch, or a keyboard other than the system's.
- **FR-010**: Sign-in flows MUST use the platform's own sign-in surfaces, not custom input screens.
- **FR-011**: Moving the window MUST NOT cause content to reload, flicker or lose position.

**Ornament (optional)**

- **FR-012**: An optional ornament MAY show the next event and who is on their way home; hiding it MUST change nothing
  else.

**Privacy and data**

- **FR-013**: Names and places MUST NOT appear in logs, crash reports or analytics.
- **FR-014**: Family sharing choices (feature 005) MUST apply on Vision Pro exactly as on iPad.
- **FR-015**: The app MUST NOT use the headset's cameras or sensors for anything beyond what the system provides to
  every app.
- **FR-016**: Settings and sign-in state MUST work independently on each headset, with no extra setup beyond what iPad
  needs.

**Verification and safety**

- **FR-017**: Every behaviour that can be checked in the simulator MUST be covered by automated tests using mock data.
- **FR-018**: A build for another platform MUST be unaffected by the visionOS work, and a build without the visionOS
  target MUST work as before.
- **FR-019**: The checks that need a real headset (see Assumptions) MUST be kept in the feature's checklist.

### Key Entities _(include if feature involves data)_

- **Dashboard window**: The main window with its panels and size state.
- **Panel**: Weather, Calendar, Tasks, Family, Photos or Now Playing, as on other platforms.
- **Ornament**: The optional strip of quick information attached to the window.
- **Unavailable feature**: A capability the headset lacks, with the message its panel shows.

## Success Criteria _(mandatory)_

### Measurable Outcomes

- **SC-001**: In the simulator, 100% of the six panels load and show mock data in the iPad app and in the native app.
- **SC-002**: Every list of unsupported features is complete: each one has a panel message and a test, and none produces
  a crash or a blank panel.
- **SC-003**: 100% of interactive elements meet the minimum target size and show a highlight when hovered, checked by
  automated tests in the simulator.
- **SC-004**: Text remains readable with no cut-off at every system text size, in both light and dark settings, checked
  in the simulator.
- **SC-005**: Zero names or places appear in logs from a full test run on the simulator.
- **SC-006**: Builds for iPhone, iPad, Mac, Apple TV and Apple Watch are unaffected: their tests pass before and after.
- **SC-007**: A person with a real headset can use the dashboard for 15 minutes without discomfort or mis-taps they
  attribute to the app (checked once a headset exists).
- **SC-008**: The native window opens in under 3 seconds on a real headset (checked once a headset exists).

## Assumptions

- **No headset, no paid account**: The owner has neither an Apple Vision Pro nor a paid developer account, so nothing
  that depends on real hardware or on iCloud, push or sharing entitlements can be verified yet.
- **Simulator**: Xcode ships a visionOS SDK and simulator SDK on this Mac (the SDK list shows visionOS 27.2). The owner
  reports downloading the visionOS simulator on 2026-12-09. The author's sandbox could not see a visionOS runtime or
  device afterwards (`simctl` listed iOS, tvOS and watchOS only), so the simulator has not been used yet. It may need
  Xcode to finish installing it, or the sandbox may hide it.
- **Designed for iPad as a first step**: Apple's visionOS documentation (making-your-app-compatible-with-visionos and
  determining-whether-to-bring-your-app-to-visionos, read 2026-12-09 through Context7, in German) says visionOS runs
  compatible iPad and iPhone apps by linking them against the iOS SDK, that many run unchanged, that they keep their
  iPadOS or iOS look and appear in a window, and that Xcode 15 and later add a "Designed for iPad" run destination for a
  project built with the iOS SDK. It also says most core features can be tested in the simulator, some only on a device,
  and that iOS-only features may need changes. That makes the first step acceptable (Story 1), and shows which features
  the iPad app relies on that the headset lacks. It is not the end goal, because it does not feel native. **Not yet
  confirmed for Sonas itself**: nobody has run this app on visionOS, and the "Designed for iPad" destination was not
  available to the author.
- **What the simulator can show**: window layout, materials, text scaling, target sizes, hover highlights, and
  functional behaviour with mock data. It cannot show real eye tracking, real hand input, depth comfort, passthrough
  lighting, performance, spatial audio, thermal behaviour or battery.
- **Volume out of scope**: Sonas has nothing to show in three dimensions, so no volume or immersive space is planned. If
  that changes, it is a separate feature.
- **Data**: The same data sources as iPad. Family sharing works as on iPad once feature 005 exists.
- **Ornament is optional**: If it costs more than a small change once the window exists, it is dropped.
- **Dependencies**: None on features 005 or 006, but family locations for different Apple IDs depend on 005.
- **Out of scope**: Immersive environments, hand-tracking apps, 3D content, shared spaces with other headsets, and
  anything using the headset's cameras.

### Needs a real Apple Vision Pro (cannot be verified in the simulator)

1. The iPad app and the native app run on a real headset, with every panel working.
2. Eye targeting and pinch accuracy on real controls, including small list rows.
3. Text comfort at the default window distance, in several rooms and lighting conditions.
4. Contrast of glass materials over real surroundings, bright and dark.
5. Performance, smoothness and heat during a 15-minute session.
6. Behaviour when moving the window, switching apps and resuming.
7. The system sign-in surfaces for Google, Todoist and Spotify on a real headset.
8. Behaviour with several headsets in one household.
9. No names or places in logs captured from a real device.
