# Sonas design modernisation: handoff for steps 3–5

This plan is for a Claude Code session running **on a Mac with Xcode 26 and simulators**, where screenshots can be
taken. It continues work started in a cloud session that could not compile Swift or render UI.

Read this whole file before changing anything. Then work through the steps in order. Each step ends with a screenshot
review before moving on.

## Contents

<!--TOC-->

- [Sonas design modernisation: handoff for steps 3–5](#sonas-design-modernisation-handoff-for-steps-35)
  - [Contents](#contents)
  - [Where things stand](#where-things-stand)
  - [Ground rules](#ground-rules)
  - [Taking screenshots](#taking-screenshots)
  - [Step 0: build and verify steps 1–2 (do this first)](#step-0-build-and-verify-steps-12-do-this-first)
  - [Step 3: layout](#step-3-layout)
  - [Step 4: motion and Liquid Glass](#step-4-motion-and-liquid-glass)
  - [Step 5: brand assets](#step-5-brand-assets)
  - [Decisions for the user](#decisions-for-the-user)
  - [Known leftovers](#known-leftovers)

<!--TOC-->

## Where things stand

Branch: `claude/brave-gauss-qw4p1r`. On top of `main` it has the two commits below, plus the one that added this file:

<!-- editorconfig-checker-disable -->

| Commit                                          | What it did                                                                        |
| ----------------------------------------------- | ---------------------------------------------------------------------------------- |
| `fix(mac): add the missing Mac app icon`        | Ten Mac icon sizes generated from the iOS master, masked to the macOS grid.        |
| `feat(design): fix panel bugs, add foundations` | Step 1 (bug fixes) and step 2 (design-system foundations). Details in the message. |

<!-- editorconfig-checker-enable -->

**None of the Swift in those commits has been compiled.** The cloud session reviewed it by hand only. Expect a few
compile errors; fixing them is part of step 0.

What steps 1–2 added that steps 3–5 should build on (all in `Sonas/Shared/` unless noted):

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

## Ground rules

These come from the constitution (`.specify/memory/constitution.md`), the lint config and the codebase. Breaking them
fails CI or review.

- **Design system first.** No one-off colours, fonts or spacing literals in views. Add a token to `Palette`,
  `Typography.swift` or `Layout` (`Tokens.swift`) instead. New colours go in `Palette` with light and dark values and
  get a contrast test in `SonasTests/Unit/DesignSystemTests.swift` (4.5:1 for text; the section tints are held to 4.5:1
  too).
- **Accessibility.** Every interactive control gets `.accessibilityInfo(label, hint:)`. Respect Dynamic Type
  (`@ScaledMetric`, text styles) and Reduce Motion (`@Environment(\.accessibilityReduceMotion)`).
- **Shared code is compiled for every platform.** `Sonas/Shared/**` builds into the iOS, macOS, tvOS 18 and watchOS 11
  targets (see the `sources:` lists in `project.yml.template`). Anything added there must compile on watchOS and tvOS,
  or be wrapped in `#if os(...)`.
- **Deployment targets are iOS 17, macOS 15, tvOS 18 and watchOS 11.** iOS 26-era APIs (Liquid Glass) need
  `if #available(iOS 26, macOS 26, tvOS 26, watchOS 26, *)` with a pre-26 fallback.
- **Keep UI-test hooks.** UI tests look up these identifiers and labels; don't rename them: `WeatherPanel`,
  `EventsPanel`, `LocationPanel`, `TasksPanel`, `PhotosPanel`, `JamPanel`, `ClockPanel`, `StartJamButton`, `JamQRCode`,
  `OfflineBanner`, `Sidebar`, `MenuBarPopover`, `AppearanceButton`, `UnitButton`, `Open Sonas`, the `Start Jam` and
  `Set Home Location` button labels, and the TV detail view identifiers (`CalendarDetailView` and friends).
  `grep -rn 'accessibilityIdentifier' Sonas` lists them all.
- **SwiftLint limits:** cyclomatic complexity 10 (error), function body 60 lines, type body 300, file 600 lines, line
  length 150 (warning at 120). Test functions named `func test…` must follow `given_…_when_…_then_…`; the newer Swift
  Testing tests use backtick names instead.
- **Commits:** gitlint caps the title at 50 characters and body lines at 72. Use conventional prefixes (`feat(…)`,
  `fix(…)`). Run `mise run lint` before committing.
- **PRs need screenshots** of every UI change (constitution §Workflow).

## Taking screenshots

One-time setup (from `specs/001-family-command-center/quickstart.md`): `mise install`, copy `project.yml.template` to
`project.yml`, fill in the `YOUR_*` placeholders, then `xcodegen generate`.

The `USE_MOCK_*` environment variables make every panel render with fixture data, so no accounts are needed:
`USE_MOCK_WEATHER`, `USE_MOCK_CALENDAR`, `USE_MOCK_LOCATION`, `USE_MOCK_TASKS`, `USE_MOCK_PHOTOS`, `USE_MOCK_JAM`.

Build and install the iOS app on a booted simulator, then launch it with mocks. `simctl` passes variables prefixed
`SIMCTL_CHILD_` to the app; the bundle ID comes from `bundleIdPrefix` in your `project.yml`.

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

Useful controls for a consistent screenshot matrix:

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
`screencapture -l <windowid>` or ⌘⇧4 then Space. For Apple TV, use an Apple TV 4K simulator (1080p and 4K).

**Minimum matrix per review:**

- iPhone 17 (or the current base model) portrait and landscape, iPhone SE-sized, iPad landscape with the sidebar open, a
  Mac window at 1200×800 and at the 900×600 minimum, Apple TV 4K, and a 46 mm Apple Watch.
- Light and dark for each.
- Default and the largest accessibility text size on iPhone and iPad.
- States: loaded, loading (launch with a slow or failing mock), empty (no mocks: Settings not configured), error, and
  stale (cached data plus a failed fetch).

Keep screenshots out of the repo unless the user asks; attach them to the PR.

## Step 0: build and verify steps 1–2 (do this first)

1. Build every target and fix compile errors: `mise run tests-unit-ios`, `mise run tests-unit-mac`,
   `mise run tests-unit-watch`, then build `TVSonas` for an Apple TV simulator. The areas most likely to need fixes:
   - `Measurement<…>.FormatStyle(width:locale:usage:numberFormatStyle:)` in `WeatherFormat.swift`.
   - `BorderlessButtonStyle` in the stale badge (`PanelView.swift`) on tvOS and watchOS.
   - `ContentUnavailableView` and `.controlSize(.small)` in `EmptyStateView.swift` on watchOS.
   - Result-builder `switch`/`if let` in `WeatherPanelView.swift`.
2. Run `mise run tests-unit-ios` and confirm the new tests pass: `WeatherFormatTests` (the exact US units come from
   Foundation; if `inHg` or `mph` assertions fail, check what Foundation returns before changing the formatter) and the
   two new section-tint tests in `DesignSystemTests`.
3. Run `mise run tests-ui-ios`, `tests-ui-mac` and `tests-ui-tv`. The Jam start button now sits inside an
   `EmptyStateView`, and empty-state copy changed (for example "Nothing scheduled" became "Nothing Scheduled"); check no
   UI test depends on the old text.
4. Screenshot the matrix above and check each step 1–2 change:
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
5. Fix anything that looks wrong, commit, and show the user before/after screenshots.

## Step 3: layout

Goal: each platform's layout reads as designed, not as a grid of equal boxes. Files:
`Sonas/Features/Dashboard/DashboardView.swift`, `Sonas/App/Shell/SonasShell.swift`, the panel views in
`Sonas/Features/*`, and `Sonas/Platform/TV/*`.

### 3.1 iPhone

- **Whole-card navigation.** Make the entire card a `NavigationLink(value: AppSection)` instead of the 44 pt chevron in
  the header (`expandable(to:)` at the bottom of `DashboardView.swift`). Keep a trailing chevron as a visual affordance.
  Exceptions: Tasks rows have their own completion buttons and Jam has buttons, so for those keep the header link or use
  a "Show All" footer link. Apply `.panelHoverEffect()` to the cards that become tappable (spec 002 T012).
- **Events grouped by day.** In `EventsPanelView.swift`, group under "Today", "Tomorrow" and weekday headers; show the
  start time in a fixed-width leading column (all-day events say "All day"); show a "Now" or "in 25 min" badge on the
  next event. Compact density: keep three rows, with the group headers counted in the budget.
- **Family avatars.** In `LocationPanelView.swift`, replace the 8 pt status dot with a 32–36 pt monogram circle with a
  per-person colour. Derive the colour deterministically from the member ID and add the avatar palette to `Palette` with
  contrast tests (white initials on each colour, 4.5:1). Show freshness as a small badge on the avatar. Reuse the avatar
  on the Mac menu-bar popover, the TV Family tile and the Watch family page.
- **Family map (expanded only).** Add a `Map` (MapKit for SwiftUI, iOS 17+) above the member list in `.expanded`
  density, with an `Annotation` per member using the avatar. Not in compact cards. Check `MapKit` availability on tvOS
  before sharing the view with the TV target.

### 3.2 iPad and Mac

- **Hero across the top.** Replace `ClockPanelView` on the iPad/Mac dashboard with `HomeHeroView` spanning the full
  width (it currently only appears on iPhone). `ClockPanelView` ticks seconds, which is distracting and redraws every
  second; drop the seconds.
- **A designed grid instead of `LazyVGrid(.adaptive)`.** The adaptive grid leaves ragged gaps because cards have
  different heights. Use `Grid` or a small custom `Layout`: for example, Events and Photos in large cells, Weather and
  Family medium, Tasks tall, Jam small. Define two or three breakpoints by available width (sidebar open and closed on
  iPad, Mac window sizes) and screenshot each.
- **Mac window background.** The detail column paints `Color.dashboardBackground` (opaque navy in dark), which clashes
  with the translucent system sidebar and makes the window feel like a web page. Try the system window background in the
  detail column with the cards keeping the palette surface. Screenshot both versions for the user to choose (see
  [Decisions](#decisions-for-the-user)).
- **Sidebar icons.** Optionally tint sidebar icons with `AppSection.tint` (as iPadOS Settings does). macOS sidebars
  normally use the accent colour; prefer leaving the Mac sidebar alone.

### 3.3 Apple TV

- **Empty states.** TV tiles use `TVPlaceholder` and detail screens use hard-coded symbol sizes
  (`.font(.system(size: 64/72/80))` in `TVTasksViews.swift`, `TVPanelDetailView.swift`, `TVPanelDetailView+Media.swift`,
  `TVAlbumPickerView.swift`). Use `ContentUnavailableView` on the detail screens and add a `Font` token for the TV
  placeholder symbol instead of literals.
- **Weather detail consistency.** `TVPanelDetailView.swift` shows the condition symbol in monochrome `secondaryLabel`;
  use `.symbolRenderingMode(.multicolor)` as the hero does.
- Focus treatment is step 4.

### 3.4 Loading skeletons

`LoadingStateView` draws generic grey bars that don't match any real layout, so content jumps when data arrives. Replace
per panel with the real row layout and placeholder data under `.redacted(reason: .placeholder)`, keeping a shimmer that
respects Reduce Motion. Start with Events and Family, which have the most visible jump.

**Screenshot review**, then commit.

## Step 4: motion and Liquid Glass

### 4.1 Motion and feedback (all supported OS versions)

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

### 4.2 Liquid Glass (OS 26, behind availability checks)

APIs (confirmed against Apple's documentation; all `iOS 26 / macOS 26 / tvOS 26 / watchOS 26`): `glassEffect(_:in:)`
(default `Glass.regular` in a capsule), `GlassEffectContainer(spacing:)`, `.buttonStyle(.glass)` and
`.buttonStyle(.glass(_:))` (for example `.glass(.clear)`), and `.glassProminent`.

Apple intends glass for the **controls and navigation layer floating over content**, not for content cards. Apply it to:

- The stale-data badge (`StaleDataBadge` in `PanelView.swift`, currently `.regularMaterial`).
- The Tasks error toast (`ToastView` in `TasksPanelView.swift`, currently a solid red rectangle): a glass capsule with a
  red symbol.
- The photo caption scrim on TV (`TVSlideshowPanelView.swift`) and in the full-screen photo viewer.
- The TV theme and unit chips (`TVChipButtonStyle` in `TVComponents.swift`): `.buttonStyle(.glass)`.
- On 26, `sonasProminentButton()` can switch to `.glassProminent` with the amber tint; check label contrast.

Wrap each in a helper in `Surfaces.swift`, for example `func sonasGlassCapsule() -> some View`, which uses `glassEffect`
on 26 and the existing material or fill before, so views stay free of `#available` branches.

**Let system chrome adopt glass.** Toolbars, the sidebar, tab bars and sheets become glass automatically when built with
the 26 SDK, but only if nothing opaque covers them. Audit the `.background(Color.dashboardBackground...)` calls in
`SonasShell.swift`, `DashboardView.swift` and the TV views. `ignoresSafeArea()` backgrounds under the navigation bar
stop the bar's glass from refracting content. Check the scroll-edge effect under the toolbar on iPhone and iPad. Don't
add `UIDesignRequiresCompatibility` to the Info.plist (it opts out of the new design).

### 4.3 Apple TV focus

`TVCardButtonStyle` (an amber ring with a 1.03 scale) gives up the system's tilt, parallax and specular highlight.
Prototype `.buttonStyle(.card)` on the tiles with the palette surface inside, optionally keeping a thin amber ring, and
compare screenshots and a screen recording of focus movement on a 4K simulator. The original style was written because
`.card`'s pale highlight fought the navy panels, so check that on tvOS 26 first.

**Screenshot review plus a short screen recording**, then commit.

## Step 5: brand assets

The current icon is a photorealistic living-room image with a baked rounded frame, a dark bezel and the word "Sonas".
The masters are fully opaque, with light-grey corners baked in outside the frame, so the system mask leaves grey corners
and a double rounded edge. The same image is used on iOS, Watch and TV; the Mac set (step 1) is a stopgap crop of it.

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

Ask before committing to these; they're taste calls:

- **Section tint hues** (rose, sky, violet, teal, magenta, green). They pass contrast, but the user may want different
  hues, or tints only on the dashboard and not the sidebar.
- **Mac detail background:** brand navy versus system window background (step 3.2).
- **TV focus:** custom amber ring versus the system card focus (step 4.3).
- **Icon direction** (step 5). Show two or three concepts before building the layered file.
- Whether the iPad and Mac hero should include the next event as well as time and weather.

## Known leftovers

Not done in steps 1–2; pick them up where they fit:

- `project.yml.template` says `xcodeVersion: '16'` while CI uses Xcode 26.4.1. Update it and regenerate the project,
  checking the generated project still builds.
- Lines already over 120 characters (warnings) in `TVPanelDetailView.swift`, `TVPanels.swift` and `TVComponents.swift`.
- About 100 spacing and padding literals in views don't use `Layout` tokens. Fix them in files you touch anyway.
- The iPhone "Connect Todoist" and "No Album Selected" empty states say "in Settings" but have no button. Add a Settings
  button (iPhone: `viewModel.showSettings()`; iPad and Mac: post `.sonasSettingsRequested`).
- `Divider().background(Color.divider)` in `MacMenuBarPopoverView.swift` does not recolour the divider;
  `.overlay(Color.divider)` does.
