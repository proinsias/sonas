# Sonas: handoff for a Mac session

This plan is for a Claude Code session running **on a Mac with Xcode 26 and simulators**, where Swift can be compiled
and screenshots taken. It continues work from cloud sessions that could do neither.

Read this whole file before changing anything. Then work through the steps in order. Each step ends with a test run and,
for UI changes, a screenshot review before moving on.

## Contents

<!--TOC-->

- [Sonas: handoff for a Mac session](#sonas-handoff-for-a-mac-session)
  - [Contents](#contents)
  - [Starting the session](#starting-the-session)
  - [Where things stand](#where-things-stand)
  - [Ground rules](#ground-rules)
  - [Building, running and taking screenshots](#building-running-and-taking-screenshots)
  - [Step 0: build and verify the uncompiled work](#step-0-build-and-verify-the-uncompiled-work)
  - [Step 1: one root view that owns the view models](#step-1-one-root-view-that-owns-the-view-models)
  - [Step 2: production blockers](#step-2-production-blockers)
  - [Step 3: usability fixes by platform](#step-3-usability-fixes-by-platform)
  - [Step 4: layout](#step-4-layout)
  - [Step 5: motion and Liquid Glass](#step-5-motion-and-liquid-glass)
  - [Step 6: brand assets](#step-6-brand-assets)
  - [Decisions for the user](#decisions-for-the-user)
  - [Known leftovers](#known-leftovers)

<!--TOC-->

## Starting the session

On the Mac, from a clone of `proinsias/sonas`:

```bash
git fetch origin claude/dazzling-mendel-z8p0og
```

```bash
git switch claude/dazzling-mendel-z8p0og
```

```bash
claude
```

Then give Claude this prompt:

> Read `docs/design/modernisation-handoff.md` and work through it from Step 0. Stop at every "Ask the user" point and at
> the end of each step to show me screenshots before committing.

Keep working on this branch (or a branch made from it) and push it when a step is done. Open a pull request only when
the user asks for one.

## Where things stand

On top of `main`, this branch has:

<!-- editorconfig-checker-disable -->

| Commit                                          | What it did                                                                                            |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| `fix(mac): add the missing Mac app icon`        | Ten Mac icon sizes generated from the iOS master, masked to the macOS grid.                            |
| `feat(design): fix panel bugs, add foundations` | Panel bug fixes and design-system foundations (the original plan's steps 1–2). Details in the message. |
| `docs(design): …`                               | This file.                                                                                             |

<!-- editorconfig-checker-enable -->

**None of the Swift in these commits has been compiled.** It was reviewed by hand only. Expect a few compile errors;
fixing them is Step 0.

This version of the plan replaces the earlier "steps 3–5" handoff. A code review of all the Apple apps found that
several headline features cannot work outside mock mode, so production fixes now come before the visual work. The
earlier steps 3–5 are now Steps 4–6 below, unchanged in substance.

### What the foundations commit added (build on it)

All in `Sonas/Shared/` unless noted:

- `DesignSystem/Colors.swift`: `Palette` section tints (`tintCalendar`, `tintWeather`, `tintTasks`, `tintFamily`,
  `tintPhotos`, `tintJam`) and `Palette.sectionTints`. `AppSection.tint` (in `Sonas/App/AppSection.swift`) maps sections
  to them. Amber `accent` stays the brand and interactive colour; tints are identity colours for icons.
- `DesignSystem/Surfaces.swift`: `.sonasCard()` (the one card surface: soft shadow in light, hairline border in dark,
  continuous corners), `.sonasProminentButton()` and `.sonasSecondaryButton(tint:)`.
- `DesignSystem/Typography.swift`: `Font.displayNumeral(size:)` (light rounded, for hero numerals 40 pt and up);
  `panelTitle` is now `.headline` off tvOS; `dataLarge` is regular weight.
- `Components/EmptyStateView.swift`: one empty/error layout. `ContentUnavailableView` in `.expanded` density, compact
  layout in dashboard cards. `ErrorStateView` uses it.
- `Components/PanelView.swift`: `PanelView(title:icon:tint:lastUpdated:)`, no header divider, no hover effect.
  `staleDataBadge(isStale:lastUpdated:onRetry:)` only shows when `isStale`.
- `Extensions/WeatherFormat.swift`: locale-aware wind, pressure and percent strings (tests in
  `SonasTests/Unit/WeatherFormatTests.swift`).
- `Extensions/Image+Platform.swift`: `Image(platformImage:)`.

### Why mocks hid the production bugs

- CI rewrites every `USE_MOCK_*` flag to `1` before the UI tests (`.github/workflows/tests.yml`, the "Patch mock flags"
  steps), so the UI tests never exercise a real service.
- The `Sonas` and `TVSonas` app targets in `project.yml.template` set `USE_MOCK_LOCATION=1` and `USE_MOCK_WEATHER=1` in
  their scheme environment, so running from Xcode also shows fake family locations and weather.

When verifying anything in Steps 1–3, run with the relevant mock **off** as well as on.

## Ground rules

These come from the constitution (`.specify/memory/constitution.md`), the lint config and the codebase. Breaking them
fails CI or review.

- **Test first.** Write the failing test before the fix (constitution §II). Unit tests go in `SonasTests/Unit/`. XCTest
  names follow `given_…_when_…_then_…`; Swift Testing tests use backtick names. View models take their services by
  protocol, and `Sonas/Shared/Mocks/` has a mock for each, so most fixes below can be tested at the view-model level.
- **Design system first.** No one-off colours, fonts or spacing literals in views. Add a token to `Palette`,
  `Typography.swift` or `Layout` (`Tokens.swift`) instead. New colours go in `Palette` with light and dark values and
  get a contrast test in `SonasTests/Unit/DesignSystemTests.swift` (4.5:1 for text; the section tints are held to 4.5:1
  too).
- **Accessibility.** Every interactive control gets `.accessibilityInfo(label, hint:)` and a hit area of at least 44 pt
  (iOS/iPadOS). Respect Dynamic Type (`@ScaledMetric`, text styles) and Reduce Motion
  (`@Environment(\.accessibilityReduceMotion)`).
- **Shared code is compiled for every platform.** `Sonas/Shared/**` builds into the iOS, macOS, tvOS 18 and watchOS 11
  targets (see the `sources:` lists in `project.yml.template`). Anything added there must compile on watchOS and tvOS,
  or be wrapped in `#if os(...)`.
- **Deployment targets are iOS 17, macOS 15, tvOS 18 and watchOS 11.** OS 26 APIs (Liquid Glass) need
  `if #available(iOS 26, macOS 26, tvOS 26, watchOS 26, *)` with a pre-26 fallback.
- **Keep UI-test hooks.** UI tests look up these identifiers and labels; don't rename them: `WeatherPanel`,
  `EventsPanel`, `LocationPanel`, `TasksPanel`, `PhotosPanel`, `JamPanel`, `ClockPanel`, `StartJamButton`, `JamQRCode`,
  `OfflineBanner`, `Sidebar`, `MenuBarPopover`, `AppearanceButton`, `UnitButton`, `Open Sonas`, the `Start Jam` and
  `Set Home Location` button labels, and the TV detail view identifiers (`CalendarDetailView` and friends).
  `grep -rn 'accessibilityIdentifier' Sonas` lists them all. If a step removes a control a test depends on (for example
  the Jam panel in Step 2.1), update the test in the same commit and say so in the message.
- **SwiftLint limits:** cyclomatic complexity 10 (error), function body 60 lines, type body 300, file 600 lines, line
  length 150 (warning at 120).
- **Commits:** gitlint caps the title at 50 characters and body lines at 72. Use conventional prefixes (`feat(…)`,
  `fix(…)`). Run `mise run lint` before committing. One commit per numbered sub-step is a good size.
- **PRs need screenshots** of every UI change (constitution §Workflow). Keep screenshots out of the repo unless the user
  asks; attach them to the PR.

## Building, running and taking screenshots

### One-time setup

Follow `specs/001-family-command-center/quickstart.md`. In short: `mise install`, copy `project.yml.template` to
`project.yml`, fill in the `YOUR_*` placeholders and `bundleIdPrefix`, then `xcodegen generate`. `project.yml` is
gitignored.

The `mise run tests-*` tasks pick the first available `iPhone <number>` simulator and an `Apple TV 4K (3rd generation)`
simulator. Install the iOS, tvOS and watchOS runtimes in Xcode → Settings → Components if they are missing.

### Running with and without mocks

The `USE_MOCK_*` environment variables make a panel use fixture data: `USE_MOCK_WEATHER`, `USE_MOCK_CALENDAR`,
`USE_MOCK_LOCATION`, `USE_MOCK_TASKS`, `USE_MOCK_PHOTOS`, `USE_MOCK_JAM`. `simctl` passes variables prefixed
`SIMCTL_CHILD_` to the app; the bundle ID comes from `bundleIdPrefix` in your `project.yml`.

All mocks on:

```bash
export SIMCTL_CHILD_USE_MOCK_WEATHER=1 \
    SIMCTL_CHILD_USE_MOCK_CALENDAR=1 \
    SIMCTL_CHILD_USE_MOCK_LOCATION=1 \
    SIMCTL_CHILD_USE_MOCK_TASKS=1 \
    SIMCTL_CHILD_USE_MOCK_PHOTOS=1 \
    SIMCTL_CHILD_USE_MOCK_JAM=1
```

```bash
xcrun simctl launch --terminate-running-process booted <bundle-id>
```

For a production-like run, set every variable to `0` (an unset variable also counts as off). In Xcode, edit the scheme's
Run → Arguments → Environment Variables, since the generated `Sonas` and `TVSonas` schemes default location and weather
mocks to on.

### Consistent screenshots

```bash
xcrun simctl status_bar booted override --time 9:41 --batteryLevel 100 --cellularBars 4
```

```bash
xcrun simctl ui booted appearance dark
```

```bash
xcrun simctl ui booted content_size accessibility-extra-extra-extra-large
```

```bash
xcrun simctl io booted screenshot screenshots/iphone-dark-ax5.png
```

The in-app appearance setting (Settings → Appearance) overrides the simulator's: leave it on **System** while capturing.
For the Mac app, run the `MacSonas` scheme with the same variables in the scheme's environment and capture with
`screencapture -l <windowid>` or ⌘⇧4 then Space. For Apple TV, use an Apple TV 4K simulator (1080p and 4K). Record focus
movement on TV with `xcrun simctl io booted recordVideo tv-focus.mov`.

**Minimum matrix per review:**

- iPhone 17 (or the current base model) portrait and landscape, an iPhone Pro Max **in landscape** (it is regular width;
  see Step 1), iPhone SE-sized, iPad landscape with the sidebar open and in Split View at one-third width, a Mac window
  at 1200×800 and at the 900×600 minimum, Apple TV 4K, and a 46 mm Apple Watch.
- Light and dark for each.
- Default and the largest accessibility text size on iPhone and iPad.
- States: loaded, loading (launch with a slow or failing mock), empty (no mocks: Settings not configured), error, and
  stale (cached data plus a failed fetch).

## Step 0: build and verify the uncompiled work

1. Build every target and fix compile errors: `mise run tests-unit-ios`, `mise run tests-unit-mac`,
   `mise run tests-unit-watch`, then build `TVSonas` for an Apple TV simulator. The areas most likely to need fixes:
   - `Measurement<…>.FormatStyle(width:locale:usage:numberFormatStyle:)` in `WeatherFormat.swift`.
   - `.buttonStyle(.borderless)` in the stale badge (`PanelView.swift`) on tvOS and watchOS.
   - `ContentUnavailableView` and `.controlSize(.small)` in `EmptyStateView.swift` on watchOS.
   - Result-builder `switch`/`if let` in `WeatherPanelView.swift`.
   - `Color(theme:)` in `Colors.swift` uses `UIColor { traits in … }` whenever UIKit can be imported, which includes
     watchOS. Check it builds there; if not, make the watchOS branch (dark values only) take precedence.
2. Run `mise run tests-unit-ios` and confirm the new tests pass: `WeatherFormatTests` (the exact US units come from
   Foundation; if `inHg` or `mph` assertions fail, check what Foundation returns before changing the formatter) and the
   two new section-tint tests in `DesignSystemTests`.
3. Run `mise run tests-ui-ios`, `tests-ui-mac` and `tests-ui-tv`. The Jam start button now sits inside an
   `EmptyStateView`, and empty-state copy changed (for example "Nothing scheduled" became "Nothing Scheduled"); check no
   UI test depends on the old text.
4. Screenshot the matrix and check each change from the foundations commit:
   - [ ] No offline badge on fresh Weather or Tasks cards; it appears when a mock fetch fails after cached data loads.
   - [ ] Forecast highs and lows switch with the °C/°F setting; wind and pressure show mph and inHg with a US region and
         km/h and hPa with a German one.
   - [ ] The weather card is no longer clipped; the compact card shows three attributes, the expanded view all seven.
   - [ ] The photo carousel crossfades every 10 s, pauses while the full-screen viewer is open, and doesn't flash grey
         between photos.
   - [ ] Section-tinted header icons; quieter headers; dark-mode cards show a hairline border and no muddy shadow;
         light-mode cards have a soft shadow.
   - [ ] Empty states look consistent; compact ones fit inside their 200 pt cards at the largest text size (if not,
         reduce the compact layout's symbol and spacing, not the text).
   - [ ] Prominent buttons have legible labels in both themes (dark amber with navy text; light burnt amber with white).
   - [ ] The Mac app has an icon in the Dock and Finder.
5. While the simulators are up, **confirm or rule out the three findings below that need a running app**. Note the
   result for each in the commit message or PR; later steps depend on them.
   - [ ] Family panel: the member list is a vertical `ScrollView` inside the card inside the dashboard's `ScrollView`
         (`LocationPanelView.memberList`), with no height bound. Does it collapse, clip or scroll inside itself?
   - [ ] Mac menus: does `CommandMenu("View")` in `MacSonasCommands.swift` produce a second "View" menu next to the
         system one?
   - [ ] tvOS: can the Calendar and Family detail screens scroll with the remote when there are more rows than fit?
         Their rows are not focusable. Use a mock with 15+ events.
6. Fix anything that looks wrong, commit, and show the user before/after screenshots.

## Step 1: one root view that owns the view models

**Problem.** `AdaptiveRootView` (`Sonas/App/SonasApp.swift`) chooses `IPadShell` when `horizontalSizeClass == .regular`
and `DashboardView` otherwise, and each creates its own view models.

- An iPhone Plus or Pro Max in landscape is regular width, so rotating it swaps in the iPad sidebar shell. Inside it,
  `DashboardView.isHostedByShell` is false (compact height), so it adds a second `NavigationStack`, a second Settings
  gear and a second `syncsToWatch`.
- Every size-class change (rotation on large iPhones, iPad Split View, Stage Manager resizing) destroys all view models
  and services and recreates them, losing navigation and scroll position and refetching everything.

**Fix.**

1. Create one root (for example `SonasRootView` in `Sonas/App/Shell/`) that owns the five view models as `@State` and
   passes them down. Choose the layout from **both** size classes: the split-view shell only when width and height are
   both regular; the phone `NavigationStack` otherwise. Remove the `makeDefault()` default arguments from
   `DashboardView.init` so a view can never quietly create its own.
2. Make `SonasShell` take the view models instead of creating them. `MacShell` and `IPadShell` become thin wrappers
   around the shared root, or go away.
3. Attach `.syncsToWatch` once, at the root.
4. Tests: UI test in `SonasUITests` that rotates an iPhone Pro Max simulator to landscape and asserts there is no
   `Sidebar`, and that a pushed detail screen survives rotation. Unit-test the layout decision as a pure function of the
   two size classes.

**Check:** Pro Max landscape shows the phone grid, not a sidebar; resizing an iPad window in Stage Manager across the
compact/regular boundary keeps the selected section and doesn't show loading skeletons again.

## Step 2: production blockers

These make headline features unusable outside mock mode. Several need a decision first; the recommended default is given
so the work can start once the user agrees.

### 2.1 Spotify Jam: the QR code is invented

`SpotifyJamService.startGroupSession()` builds `https://open.spotify.com/jam/<random UUID>`. The comment in the code
says the Spotify iOS SDK has no group-session API. Scanning the code leads to a Jam that does not exist, while the panel
says "Scan to join the Jam". On Mac the panel always shows "Spotify Not Installed" with a link to the iOS App Store
page, yet takes a dashboard card and a sidebar section (⌘7).

**Ask the user** (see [Decisions](#decisions-for-the-user)). Recommended default: hide the Jam panel and its sidebar
section on every platform until a real join link can be obtained (check the current Spotify Web API and iOS SDK docs
first; if a supported endpoint now exists, implement it instead). Optionally replace it with the read-only "Now Playing"
panel that tvOS already has (`TVSpotifyReadService`).

- Gate the panel behind one flag (for example `FeatureFlags.jamEnabled`, false), not by deleting code.
- Update `JamPanel`, `StartJamButton` and `JamQRCode` UI tests: skip them with a clear reason while the flag is off.
  This is the one place a test is disabled deliberately; say so in the commit message and the PR.
- Remove `.jam` from the sidebar, the ⌘7 shortcut, the "Navigate"/"View" menus and Settings while hidden.

### 2.2 Weather: there is no way to set a home location

`AppConfiguration.homeLocation` is only set by the TV mock path and by `LocationSearchView` in `SettingsView.swift`,
which is a placeholder that says "Location search coming soon". So the Weather card, the weather half of the iPhone and
TV heroes, the Watch weather page and the weather complication are always empty in production. Apple TV has no Settings
screen at all for this.

1. Replace `LocationSearchView` with a working search using `MKLocalSearchCompleter` (results list as you type) and
   `MKLocalSearch` to resolve the chosen result to a coordinate and a display name ("Dublin, Ireland"). Check the
   current MapKit docs; on iOS 18 / macOS 15 there may be newer address APIs.
2. Add "Use Current Location" at the top of the list (one-shot `CLLocationManager.requestLocation()` plus reverse
   geocoding), which is what most families will want.
3. Give the sheet a Cancel button on **every** platform (`ToolbarItem(placement: .cancellationAction)`). Today the
   toolbar items are iOS-only, so on Mac the sheet cannot be closed. Do the same for `AlbumPickerView`.
4. Make `WeatherViewModel` react to `homeLocation` changes (for example `.task(id:)` on the coordinate, or observe
   `AppConfiguration`) so the panel loads straight after the user picks a place instead of after a relaunch.
5. Apple TV: add the same search to the TV, reached from the Weather hero's "not set up" state, since UserDefaults are
   per device. Put the coordinate in `NSUbiquitousKeyValueStore` as well so iPhone and TV share it. **Ask the user**
   whether syncing it through iCloud is acceptable.
6. Tests: `WeatherViewModel` loads after `homeLocation` goes from nil to set; search result → saved coordinate and name
   (wrap `MKLocalSearch` behind a protocol so it can be mocked).

**Check (mocks off):** set a location on iPhone; Weather card, hero, Watch page and complication all fill in.

### 2.3 Family locations: names, duplicates and live updates

In `Sonas/Features/Location/LocationService.swift`:

- **Names:** `publish(location:)` writes `record["displayName"] = AppConfiguration.shared.homeLocationName`, the home
  location's name (empty for everyone today). There is no setting for "your name".
- **Duplicates:** every publish creates a new `CKRecord` with a fresh ID, and members are keyed by record ID, so the
  list gains a duplicate person each time someone moves 50 m. Records are never deleted.
- **No live updates:** a `CKQuerySubscription` is saved, but nothing registers for or handles remote notifications, so
  it never triggers a refresh.
- **Updates stop after navigating:** `stopPublishing()` calls `continuation?.finish()`. The stream is created once in
  `init`, so after the Family panel first disappears (iPhone push, iPad sidebar switch), `start()` iterates a finished
  stream and live updates stop for the session.
- **Mac notifications:** `LocationViewModel` posts an "X arrived" notification whenever a member's place differs from
  `lastKnownPlaces`, which starts empty, so every member triggers one on every launch.

Fix in this step:

1. Add a "Your name" field in Settings (stored in `AppConfiguration`, defaulting to the device owner's first name where
   available) and publish it as `displayName`.
2. Use one record per person, updated in place: a stable record ID (for example derived from
   `CKContainer.userRecordID()` plus a device-independent key), fetched and modified on each publish, so a person
   appears once.
3. Create a fresh `AsyncStream` on each `start()` (or keep the stream open and only stop location updates in
   `stopPublishing()`).
4. Register for remote notifications on iOS and macOS and call `refresh()` when a CloudKit notification arrives.
5. Seed `lastKnownPlaces` from the first update without notifying, so only real changes notify.
6. Replace the city-level place name with something useful: "Home" when within ~150 m of `homeLocation`, otherwise the
   placemark's `name` or locality.
7. Tests: two publishes from one device → one member; stop then start → updates still arrive; first load → no arrival
   notification (inject a notification-service protocol; `MacNotificationService` already has one).

**Then stop and ask the user about sharing.** The records live in the CloudKit **private** database, which belongs to
one Apple ID. Family members with their own Apple IDs can never see each other, which is the whole point of the panel.
Fixing that means a shared zone and `CKShare` invitations, a sharing UI and a migration: a feature, not a fix. Recommend
specifying it with `/speckit-specify` as its own feature (005) rather than doing it in this handoff. Until then, change
the Family empty state to say what works today (devices signed in to the same Apple ID).

### 2.4 Apple Watch gets data only rarely

`SyncsToWatch` (`Sonas/App/WatchSync.swift`) sends a snapshot only while the iPhone app is in the foreground and data
changes, and `push()` skips sending when there are no members and no weather, so a family with calendars but no location
or weather never gets events on the watch.

1. Send whenever any of events, members or weather is non-empty, and when the °C/°F setting changes.
2. Also send from the background refresh task in `SonasApp.init` (it already fetches weather and tasks; add events).
3. On the watch, show "Updated 20 min ago" in `secondaryLabel`, not `errorRed` with a wifi-slash icon, until the data is
   genuinely old (say an hour); a stale snapshot is normal on a watch.
4. Tests: `WatchSnapshotTests` for "events only" snapshots.

**Screenshot review**, then commit each sub-step.

## Step 3: usability fixes by platform

### 3.1 All platforms

- **Refresh flashes skeletons.** `EventsViewModel.load()`, `PhotoViewModel.load()` and `LocationViewModel.start()` set
  `isLoading = true` every time, and their panels show `LoadingStateView` whenever `isLoading` is true, so content
  blinks to grey bars on every refresh, every return to the dashboard and every photo-library change. Show the skeleton
  only when there is no content yet (as `WeatherPanelView` and `TasksPanelView` already do), and use a separate
  `isRefreshing` for refreshes. Test each view model: refresh with data present keeps the data and doesn't set the
  first-load flag.
- **Empty states with nowhere to go.** "Connect Todoist", "No Album Selected", "Todoist Disconnected", "Not Configured"
  (Weather) and "No Locations Yet" say "in Settings" but have no button. Add an "Open Settings" button: iPhone
  `viewModel.showSettings()`; iPad and Mac post `.sonasSettingsRequested`. After Step 1 a single closure in the
  environment (for example `\.openSonasSettings`) is cleaner than a notification.
- **Copy that points at non-existent settings.** "Turn on location sharing in Settings" (Family) and "Complete setup in
  Settings" (`PanelError.notConfigured`) refer to settings the app doesn't have. Rewrite each to name the actual
  control.
- **One name per concept.** Use the same section name on every surface and keep the identifiers:

  <!-- editorconfig-checker-disable -->

  | Concept  | Now (sidebar / card / TV / Watch or menu bar)         | Use                           |
  | -------- | ----------------------------------------------------- | ----------------------------- |
  | Location | Location / Family / Family / Family Locations         | Family                        |
  | Calendar | Calendar / Events / Coming Up / Next up               | Calendar ("Next up" on Watch) |
  | Music    | Jam / Spotify Jam / Now Playing (a different feature) | Depends on decision 2.1       |

  <!-- editorconfig-checker-enable -->

  **Ask the user** before renaming. Change `AppSection.title` and the panel titles; check UI tests that look up text.

- **Temperature unit follows the region.** `AppConfiguration.useFahrenheit` defaults to `false`, while wind and pressure
  follow the locale, so a US user sees "22°" next to "12 mph". Default it from `Locale.current.measurementSystem == .us`
  until the user changes it. Test with pinned locales.
- **Offline is a warning, not an error.** `OfflineBanner` (`SonasShell.swift`) is a solid `errorRed` bar and its "last
  updated" text is a fixed string. Use a quieter treatment (amber or neutral, matching `staleDataBadge`) and
  `Text(date, style: .relative)` so the age stays current. Show "Offline" alone when the time is unknown, not "last
  updated unknown".
- **Context menu.** "Add Reminder" on event rows only opens Reminders; remove it or create a real reminder with
  EventKit. On tvOS the "Copy" items do nothing; leave them out there.

### 3.2 iPhone and iPad

- **iPad dashboard can't be refreshed by touch.** `DashboardView.wideLayout` is a plain `ScrollView`. Use
  `RefreshableScrollView` and add the same toolbar Refresh button the detail screens have.
- **Tasks.**
  - Completing the last task in a project leaves an empty project header, and "All Done" never shows:
    `TasksViewModel.completeTask` filters the array to `[]` instead of removing the key. Remove empty keys. Test it.
  - Add undo: an "Undo" toast for ~5 s before calling Todoist (or a reopen call after), instead of completing instantly.
    Matters most on a shared wall iPad and on the TV.
  - The completion button is about 24 pt; give it a 44 pt hit area (`.frame(minWidth: 44, minHeight: 44)` and
    `.contentShape`). The 6 pt priority dot relies on colour alone; use a flag symbol or a coloured ring like Todoist.
  - Sort projects in Todoist's order, not alphabetically, and show overdue due dates in `errorRed`.
  - The compact card is a fixed-height scroll view with its own pull-to-refresh inside the dashboard's scroll view. Show
    the first N tasks with a "+N more" row that opens the detail screen, as Events does.
- **Photos.**
  - All photos load at 400×400 **pixels** (`PhotoViewModel.loadThumbnail`), so cards look soft and the full-screen
    viewer is badly upscaled. Request a target size from the view's size times `displayScale`, and use `loadFullImage`
    (after the 3.4 fix) in the viewer.
  - The "full-screen" viewer is a `.sheet` (page sheet on iPhone, form sheet on iPad); use `.fullScreenCover` on iOS.
  - The viewer uses `scaledToFill`, which crops; use `scaledToFit` there. Check the white "Close" button is legible in
    light mode, where the navigation bar is light.
- **Family panel.** Act on the Step 0 finding: if the nested scroll view collapses or scrolls inside the card, render
  rows in a plain `VStack` capped at N with "+N more", as Events does.
- **iPhone keyboard shortcuts.** `SonasCommands` posts navigation and Settings notifications that only `SonasShell`
  listens for, so ⌘, and ⌘1–7 do nothing on iPhone with a keyboard. Step 1 makes this easy to wire up.

### 3.3 Mac

- **Menus.** If Step 0 confirmed a duplicate "View" menu, replace `CommandMenu("View")` with
  `CommandGroup(before: .sidebar)` so the sections join the system View menu. Move "Refresh All" from the Edit menu
  (`CommandGroup(after: .pasteboard)`) to the View menu.
- **Settings.** Mac apps open Settings in their own window. Add a `Settings { … }` scene and point ⌘, at it; keep the
  sidebar entry on iPad only. **Ask the user** if they prefer the sidebar.
- **Notifications.**
  - Request permission when the user first turns a notification on, not in `MacSonasApp.init`.
  - Add Settings toggles for arrival and event notifications. Today every event gets a reminder 15 minutes before
    (`EventsViewModel.load`), with no way to turn it off.
  - Clicking a notification while the main window is closed does nothing visible: the only listener for
    `.sonasWindowOpenRequested` is inside that window. Handle it at the app level (for example in an
    `NSApplicationDelegateAdaptor`, or keep a hidden listener in the `MenuBarExtra` content) and navigate after the
    window opens.
- **Menu bar popover.** `MenuBarState.refresh()` sets `lastUpdated` to the moment it _read the cache_, so old data says
  "just now"; use the cached data's own `fetchedAt`. `nextEvent` is only replaced when a new one exists, so an event
  that has started stays on screen; recompute it every time (including clearing it). The popover only reads the cache,
  so its data is as old as the last time the main window refreshed; consider a light live refresh when it opens.
- **One window.** ⌘N opens more windows, each with its own view models and services, and navigation shortcuts reach all
  of them. Prefer a single `Window` scene for a dashboard. If multiple windows stay, route commands with
  `focusedSceneValue`. **Ask the user.**
- `Divider().background(Color.divider)` in `MacMenuBarPopoverView.swift` does not recolour the divider;
  `.overlay(Color.divider)` does.

### 3.4 Apple TV

- **Photo performance.** `PhotoService.loadFullImage` requests `PHImageManagerMaximumSize` and `loadThumbnail` encodes
  every result with `pngData()`. Every 10 s the TV slideshow, the photo detail screen, the ambient view and the Top
  Shelf writer decode a full-resolution photo and re-encode it as PNG (the Top Shelf file is PNG data named `.jpg`).
  Request the screen's pixel size (3840×2160 at most), return the image (or JPEG data) instead of PNG, and keep the
  previous photo on screen while the next loads (the detail view currently drops to a spinner on black).
- **Task completion.** One click on a task row completes it in Todoist. Add a confirmation or the undo from 3.2.
- **Play/Pause.** In the photo viewer it opens the album picker. Play/Pause should start and stop the slideshow; put
  "Choose Album" in a visible button or the navigation bar.
- **Scrolling.** Act on the Step 0 finding: if the Calendar and Family detail screens can't scroll, make the rows
  focusable (as Tasks rows are) or add `.focusable()` to the scroll content.
- **Weather hero.** When weather isn't set up it says "Weather unavailable" next to a wifi-slash icon, which suggests a
  network problem. Show the 2.2 "set location" state instead, and the offline icon only when offline.
- Replace `print` in `TVShell.writeTopShelfSnapshot` with `SonasLogger`.

### 3.5 Apple Watch

- The Family page is a non-scrolling `VStack`; with five or more members it is cut off. Use a `ScrollView` or a `List`
  on that page.
- The first page is a large clock, which repeats the watch's own time. Lead with weather and the next event instead, and
  keep the time small or drop it. **Ask the user.**

**Screenshot review**, then commit each sub-step.

## Step 4: layout

Goal: each platform's layout reads as designed, not as a grid of equal boxes. Files:
`Sonas/Features/Dashboard/DashboardView.swift`, `Sonas/App/Shell/SonasShell.swift`, the panel views in
`Sonas/Features/*`, and `Sonas/Platform/TV/*`.

### 4.1 iPhone

- **Whole-card navigation.** Make the entire card a `NavigationLink(value: AppSection)` instead of the 44 pt chevron in
  the header (`expandable(to:)` at the bottom of `DashboardView.swift`). Keep a trailing chevron as a visual affordance.
  Exceptions: Tasks rows have their own completion buttons and Jam has buttons, so for those keep the header link or use
  a "Show All" footer link. Apply `.panelHoverEffect()` to the cards that become tappable (spec 002 T012).
- **No duplicate weather.** The hero shows the current temperature and condition, and so does the Weather card just
  below. On iPhone, drop the current-conditions row from the compact Weather card (keep attributes and forecast), or
  merge the card into the hero.
- **Events grouped by day.** In `EventsPanelView.swift`, group under "Today", "Tomorrow" and weekday headers; show the
  start time in a fixed-width leading column (all-day events say "All day"); show a "Now" or "in 25 min" badge on the
  next event. Compact density: keep three rows, with the group headers counted in the budget.
- **Family avatars.** In `LocationPanelView.swift`, replace the 8 pt status dot with a 32–36 pt monogram circle with a
  per-person colour. Derive the colour deterministically from the member ID and add the avatar palette to `Palette` with
  contrast tests (white initials on each colour, 4.5:1). Show freshness as a small badge on the avatar. Reuse the avatar
  on the Mac menu-bar popover, the TV Family tile and the Watch family page. Needs real names (Step 2.3).
- **Family map (expanded only).** Add a `Map` (MapKit for SwiftUI, iOS 17+) above the member list in `.expanded`
  density, with an `Annotation` per member using the avatar. Not in compact cards. Check `MapKit` availability on tvOS
  before sharing the view with the TV target. Only useful once family members can see each other (Step 2.3's sharing
  decision); until then it shows the user's own devices.

### 4.2 iPad and Mac

- **Hero across the top.** Replace `ClockPanelView` on the iPad/Mac dashboard with `HomeHeroView` spanning the full
  width (it currently only appears on iPhone). `ClockPanelView` ticks seconds, which is distracting and redraws every
  second; drop the seconds.
- **A designed grid instead of `LazyVGrid(.adaptive)`.** The adaptive grid leaves ragged gaps because cards have
  different heights. Use `Grid` or a small custom `Layout`: for example, Events and Photos in large cells, Weather and
  Family medium, Tasks tall, Jam small (if still shown). Define two or three breakpoints by available width (sidebar
  open and closed on iPad, Mac window sizes) and screenshot each.
- **Mac window background.** The detail column paints `Color.dashboardBackground` (opaque navy in dark), which clashes
  with the translucent system sidebar and makes the window feel like a web page. Try the system window background in the
  detail column with the cards keeping the palette surface. Screenshot both versions for the user to choose.
- **Sidebar icons.** The Dashboard uses a clock symbol; `square.grid.2x2` reads as "overview". Optionally tint iPad
  sidebar icons with `AppSection.tint` (as iPadOS Settings does). macOS sidebars normally use the accent colour; prefer
  leaving the Mac sidebar alone.

### 4.3 Apple TV

- **Empty states.** TV tiles use `TVPlaceholder` and detail screens use hard-coded symbol sizes
  (`.font(.system(size: 64/72/80))` in `TVTasksViews.swift`, `TVPanelDetailView.swift`, `TVPanelDetailView+Media.swift`,
  `TVAlbumPickerView.swift`). Use `ContentUnavailableView` on the detail screens and add a `Font` token for the TV
  placeholder symbol instead of literals.
- **Weather detail consistency.** `TVWeatherCurrentView` shows the condition symbol in monochrome `secondaryLabel`; use
  `.symbolRenderingMode(.multicolor)` as the hero does.
- Focus treatment is Step 5.

### 4.4 Loading skeletons

`LoadingStateView` draws generic grey bars that don't match any real layout, so content jumps when data arrives. Replace
per panel with the real row layout and placeholder data under `.redacted(reason: .placeholder)`, keeping a shimmer that
respects Reduce Motion. Start with Events and Family, which have the most visible jump.

**Screenshot review**, then commit.

## Step 5: motion and Liquid Glass

### 5.1 Motion and feedback (all supported OS versions)

- **Task completion** (`TasksPanelView.swift`, and `TVTasksViews.swift` without haptics):
  `.sensoryFeedback(.success, trigger:)`, `.symbolEffect(.bounce)` on the checkmark, and wrap the optimistic removal in
  `withAnimation` so the row animates out. On failure, the row reappears and the toast shows; use `.error` feedback.
- **Numbers:** `.contentTransition(.numericText())` on the clocks, temperatures and `+N more` counts; they already use
  `.monospacedDigit()`.
- **Photos:** a matched-geometry or `.navigationTransition(.zoom(sourceID:in:))` (iOS 18+, behind `#available`) from the
  carousel into the full-screen viewer.
- **Symbols:** subtle `.symbolEffect` on state changes (offline icon, Jam start). No looping effects on a wall-mounted
  dashboard; they cost power and catch the eye.
- Gate every animation on Reduce Motion.

### 5.2 Liquid Glass (OS 26, behind availability checks)

APIs (all `iOS 26 / macOS 26 / tvOS 26 / watchOS 26`; confirm against Apple's current documentation):
`glassEffect(_:in:)` (default `Glass.regular` in a capsule), `GlassEffectContainer(spacing:)`, `.buttonStyle(.glass)`
and `.buttonStyle(.glass(_:))` (for example `.glass(.clear)`), and `.glassProminent`.

Apple intends glass for the **controls and navigation layer floating over content**, not for content cards. Apply it to:

- The stale-data badge (`StaleDataBadge` in `PanelView.swift`, currently `.regularMaterial`).
- The Tasks error toast (`ToastView` in `TasksPanelView.swift`, currently a solid red rectangle): a glass capsule with a
  red symbol. Also the undo toast from Step 3.2.
- The photo caption scrim on TV (`TVSlideshowPanelView.swift`) and in the full-screen photo viewer.
- The TV theme and unit chips (`TVChipButtonStyle` in `TVComponents.swift`): `.buttonStyle(.glass)`.
- On 26, `sonasProminentButton()` could switch to `.glassProminent` with the amber tint. **Decided 2026-12-14: keep
  `.borderedProminent`.** The solid fill has an asserted 4.5:1 label contrast; a glass tint moves with the backdrop, so
  no test could assert it.

Wrap each in a helper in `Surfaces.swift`, for example `func sonasGlassCapsule() -> some View`, which uses `glassEffect`
on 26 and the existing material or fill before, so views stay free of `#available` branches.

**Let system chrome adopt glass.** Toolbars, the sidebar, tab bars and sheets become glass automatically when built with
the 26 SDK, but only if nothing opaque covers them. Audit the `.background(Color.dashboardBackground...)` calls in
`SonasShell.swift`, `DashboardView.swift` and the TV views. `ignoresSafeArea()` backgrounds under the navigation bar
stop the bar's glass from refracting content. Check the scroll-edge effect under the toolbar on iPhone and iPad. Don't
add `UIDesignRequiresCompatibility` to the Info.plist (it opts out of the new design).

### 5.3 Apple TV focus

`TVCardButtonStyle` (an amber ring with a 1.03 scale) gives up the system's tilt, parallax and specular highlight.
Prototype `.buttonStyle(.card)` on the tiles with the palette surface inside, optionally keeping a thin amber ring, and
compare screenshots and a screen recording of focus movement on a 4K simulator. The original style was written because
`.card`'s pale highlight fought the navy panels, so check that on tvOS 26 first.

**Screenshot review plus a short screen recording**, then commit.

## Step 6: brand assets

The current icon is a photorealistic living-room image with a baked rounded frame, a dark bezel and the word "Sonas".
The masters are fully opaque, with light-grey corners baked in outside the frame, so the system mask leaves grey corners
and a double rounded edge. The same image is used on iOS, Watch and TV; the Mac set is a stopgap crop of it.

1. **Design one glyph-based icon** with no text and no baked corners. A suggested direction (the user decides): a warm
   amber sun rising over a simple roofline on the brand navy (#0D1B2A to #1A2B4A); "sonas" is Irish for happiness. It
   must read at 29 pt (Settings) and on the Watch's circular mask.
2. **Build it in Icon Composer** (ships with Xcode 26) as a layered `.icon` file, with separate background, roof and sun
   layers so the system can produce the default, dark, tinted and clear variants. Add it to the iOS and Watch targets,
   and replace the Mac stopgap PNGs (macOS 26 reads `.icon` too; keep PNGs if the macOS 15 deployment target still needs
   them).
3. **tvOS:** rebuild `TVSonas/Assets.xcassets/App Icon & Top Shelf Image.brandassets` with real parallax layers (back:
   navy gradient; middle: roofline; front: sun) at 400×240 and 1280×768 for the App Store. Today all three layers are
   the same flat image. Design proper Top Shelf banners instead of the letterboxed icon: Top Shelf Image 1920×720 (@2x
   3840×1440) and Top Shelf Image Wide 2320×720 (@2x 4640×1440). The Wide slot currently holds a 1920×720 image; confirm
   the sizes each slot asks for in Xcode's asset inspector.
4. **Mac menu bar:** replace `house.fill` in `MenuBarExtra` (`Sonas/Platform/macOS/MacSonasApp.swift`) with a template
   image of the new glyph (monochrome, 16–18 pt, with `isTemplate` so it follows the menu bar's appearance).
5. Screenshot the Home Screen (default, dark and tinted), the Watch grid, the TV Home Screen with focus, the Dock and
   the menu bar.

## Decisions for the user

Ask before committing to these. Each has a recommended default.

<!-- editorconfig-checker-disable -->

| Decision                        | Step | Recommended default                                                                    |
| ------------------------------- | ---- | -------------------------------------------------------------------------------------- |
| Spotify Jam                     | 2.1  | Hide it everywhere until a real join link exists; optionally show "Now Playing".       |
| Share home location via iCloud  | 2.2  | Yes, through `NSUbiquitousKeyValueStore`, so the TV needn't be set up separately.      |
| Family sharing across Apple IDs | 2.3  | Specify as its own feature (005) with `/speckit-specify`; not part of this handoff.    |
| Section names                   | 3.1  | "Family" and "Calendar" everywhere; Jam/Now Playing per decision 2.1.                  |
| Mac Settings                    | 3.3  | A standard Settings window (⌘,); sidebar entry on iPad only.                           |
| Mac windows                     | 3.3  | A single `Window` scene.                                                               |
| Watch first page                | 3.5  | Weather and next event first; small or no clock.                                       |
| Section tint hues               | 4    | Keep the current six (they pass contrast); tints on the dashboard, optional sidebar.   |
| Mac detail background           | 4.2  | Show navy and system background side by side; the user picks.                          |
| Hero contents on iPad and Mac   | 4.2  | Time, weather and the next event.                                                      |
| TV focus                        | 5.3  | Decide from the recording: custom amber ring versus system `.card`.                    |
| Icon direction                  | 6    | Show two or three concepts before building the layered file.                           |
| Prominent button glass          | 5.2  | Keep `.borderedProminent` (decided 2026-12-14): glass makes label contrast untestable. |

<!-- editorconfig-checker-enable -->

## Known leftovers

Pick these up where they fit:

- `project.yml.template` says `xcodeVersion: '16'` while CI uses Xcode 26.4.1, and its header points to a `SETUP.md`
  that doesn't exist (the quickstart is `specs/001-family-command-center/quickstart.md`). Update both and regenerate the
  project, checking it still builds.
- Add a CI job, or at least a documented local run, of the UI tests with mocks **off** for the empty states, so missing
  setup paths (like 2.2) show up as failures rather than passing on fixtures.
- Lines already over 120 characters (warnings) in `TVPanelDetailView.swift`, `TVPanels.swift` and `TVComponents.swift`.
- About 100 spacing and padding literals in views don't use `Layout` tokens. Fix them in files you touch anyway.
- `HomeHeroView.accessibilitySummary` reads `Date.now` outside the `TimelineView`, so VoiceOver can announce a stale
  time; build the label from the timeline's `context.date`.
- Settings has no Apple Calendar (EventKit) permission status, and the iPhone Todoist field has no hint on where to find
  the token (the TV screen has one: Todoist → Settings → Integrations → Developer).
- When the main README is next updated, correct the claims the review found to be untrue today: "Real-time positions for
  every family member" with labels like "At home", and the Spotify Jam QR code.
