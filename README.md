# Sonas

**Sonas** (SUN-əs, from the Irish for _happiness_) is a Family Command Center — a single always-on dashboard that shows
the whole family at a glance: where everyone is, what's coming up, what the weather looks like, shared photos, the
household task list, and a Spotify Jam QR code for shared listening.

## Contents

<!--
Table of contents updated via:
uvx --from md-toc md_toc --in-place github -- README.md
-->
<!--TOC-->

- [Sonas](#sonas)
  - [Contents](#contents)
  - [Features](#features)
  - [Platform Support](#platform-support)
  - [Service integrations](#service-integrations)
  - [Developer Guides](#developer-guides)
    - [Running tests](#running-tests)
  - [Per-family data isolation](#per-family-data-isolation)
  - [Privacy](#privacy)
  - [Use of speckit](#use-of-speckit)
  - [What to build next](#what-to-build-next)
    - [iOS Support](#ios-support)

<!--TOC-->

## Features

<!-- editorconfig-checker-disable -->

| Panel                | What it shows                                                                                                                   |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| **Date & Time**      | Live clock updating every second; full date in prose form                                                                       |
| **Family Locations** | Real-time positions for every family member with reverse-geocoded labels (e.g. "At home", "Near school")                        |
| **Upcoming Events**  | Next events from iCloud and Google Calendar, within a 48-hour window                                                            |
| **Weather**          | Current conditions, "feels like", humidity, wind, pressure, air quality index, sunrise/sunset, moon phase, and a 7-day forecast |
| **Family Tasks**     | Open Todoist tasks grouped by project; tap to mark complete (syncs back to Todoist)                                             |
| **Family Photos**    | Auto-rotating carousel of your iCloud Shared Album (10-second crossfade, tap to browse)                                         |
| **Spotify Jam**      | QR code for starting a shared Spotify Jam session; tap to end                                                                   |

<!-- editorconfig-checker enable -->

The layout adapts to each device:

- **iPhone** — a glance-ordered single column (time and weather hero first); each card's chevron opens a full-screen
  detail view. Landscape uses an adaptive grid.
- **iPad and Mac** — a shared sidebar shell. The Dashboard is an adaptive grid; every other section shows one panel
  expanded. Settings is a sidebar section (⌘,). iPad has an opt-in _Always-on display_ mode (screen stays on, with
  burn-in protection) for wall mounting.
- **Apple TV** — a glanceable home screen (clock and weather hero, photo slideshow, events, tasks, family, now playing)
  that is fully navigable with the remote. The screensaver is disabled; a pixel shift and an ambient animation protect
  the display.
- **Apple Watch** — pages for time and weather, family and the next event, fed by the iPhone, plus complications.
- **Appearance** — System, Light, Dark or Auto (light 07:00–19:00) on every platform except watchOS (dark only).

## Platform Support

| Platform | Minimum OS  |
| -------- | ----------- |
| iOS      | iOS 17+     |
| iPadOS   | iPadOS 17+  |
| macOS    | macOS 15+   |
| watchOS  | watchOS 11+ |
| tvOS     | tvOS 18+    |

## Service integrations

The production implementation, following the spec and plan in `specs/001-family-command-center/`. All panels fetch live
data through protocol-based service layers, with SwiftData caching so the dashboard renders immediately from cache while
fresh data loads in the background.

<!-- editorconfig-checker disable -->

| Service         | Technology                                      | Notes                                                                                                                                                                                            |
| --------------- | ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Family location | CloudKit private container                      | Your iPhone publishes its GPS; iPad, Mac and Apple TV only read it (iPhone, iPad and Mac hear changes via `CKQuerySubscription`, Apple TV polls). Apple's Find My API is not publicly available. |
| Weather         | Apple WeatherKit + Open-Meteo                   | WeatherKit for all conditions; Open-Meteo Air Quality API fills the AQI gap (free, no API key)                                                                                                   |
| Calendar        | EventKit (iCloud) + Google Calendar REST API v3 | iCloud via system EventKit; Google via GoogleSignIn-iOS OAuth 2.0                                                                                                                                |
| Tasks           | Todoist REST API v2                             | Personal API token entered by user at runtime; optimistic completion with rollback                                                                                                               |
| Photos          | PhotoKit — iCloud Shared Album                  | `PHAssetCollectionSubtype.albumCloudShared`; family selects album once in Settings                                                                                                               |
| Spotify Jam     | Spotify iOS SDK (`SPTAppRemote`)                | QR code generated via CoreImage; requires Spotify app installed                                                                                                                                  |
| Cache           | SwiftData (on-device only)                      | TTL per data type: weather 1 hr, location 5 min, tasks 24 hr                                                                                                                                     |

<!-- editorconfig-checker-enable -->

There is no custom backend. All data is fetched on-device directly from Apple frameworks or third-party REST APIs.

### Apple TV, Apple Watch and credentials

- **Google Calendar on Apple TV** is a handoff, not a sign-in on the TV: Google's TV (device-code) sign-in does not
  allow the Calendar scope. Connect Google Calendar in Sonas on iPhone or Mac; it publishes the refresh token to the
  shared iCloud Keychain and the Apple TV picks it up (same Apple ID, iCloud Keychain on; allow a few minutes).
- **Todoist on Apple TV** uses the same shared keychain, or the token can be typed on the TV.
- **Photos on Apple TV**: choose the album on the TV itself (Photos tile, or Play/Pause in the viewer); album
  identifiers are device-specific, so the iPhone's choice doesn't carry over.
- **Apple Watch** gets its data from the iPhone over WatchConnectivity and is embedded in the iOS app.
- **Capabilities to provision** (Apple Developer account → Identifiers): App Group `group.com.sonas.watch` (watch app
  and complications; constant `WatchSnapshotStorage.appGroupID`) and `group.com.sonas.topshelf` (Top Shelf); the
  keychain group `<TeamID>.<bundle prefix>.sonas.shared` is derived from `bundleIdPrefix` automatically
  (`$(AppIdentifierPrefix)`) for iOS, tvOS and macOS. App Group IDs are global, so if `group.com.sonas.*` is already
  taken, pick your own (for example `group.<your prefix>.sonas.watch`) and change it in `WatchSnapshotStorage.swift` and
  the two `project.yml.template` entries.

## Developer Guides

See the [Quickstart](specs/001-family-command-center/quickstart.md) guide for how to build and modify this application.

### Running tests

All test tasks are managed via [`mise`](https://mise.jdx.dev/). Run `mise install` once to install all tools, then:

<!-- editorconfig-checker-disable -->

| Command                     | What it does                                            |
| --------------------------- | ------------------------------------------------------- |
| `mise run tests-unit-ios`   | Unit & contract tests on iOS Simulator                  |
| `mise run tests-unit-mac`   | Mac-only unit tests (shared logic covered by iOS tests) |
| `mise run tests-unit-watch` | watchOS compilation check (no XCTest runner on watchOS) |
| `mise run tests-ui-ios`     | UI tests on iOS Simulator                               |
| `mise run tests-ui-ipad`    | iPad layout UI tests on an iPad Simulator               |
| `mise run tests-ui-mac`     | UI tests on macOS (native)                              |
| `mise run tests-ui-tv`      | UI tests on tvOS Simulator                              |
| `mise run tests-unit`       | All unit tests                                          |
| `mise run tests-ui`         | All UI tests                                            |
| `mise run tests`            | Everything, one task at a time                          |
| `mise run coverage-ios`     | Coverage gate on the last `tests-unit-ios` run          |

<!-- editorconfig-checker-enable -->

There is no `tests-ui-watch`: Apple's XCUITest framework is unavailable on watchOS, so UI automation is not possible on
that platform.

There is no `tests-unit-tv`: all shared business logic is exercised by `tests-unit-ios`. The tvOS-specific layer
(authentication flow, Spotify read service, calendar service) is covered by the UI tests in `tests-ui-tv`, which run
`TVSonasUITests` on a simulator and include functional tests for those components.

## Per-family data isolation

<!-- editorconfig-checker-disable -->

| Layer                  | Isolation mechanism                                                                                                                          |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| CloudKit location data | Each family uses its own container (`iCloud.<prefix>.sonas`, the iOS app's, listed by all three apps), tied to their Apple Developer account |
| Google Calendar tokens | OAuth tokens are stored per-user in Keychain; the refresh token syncs only to your own Apple TV                                              |
| Todoist API tokens     | Stored in device Keychain; entered at runtime per user                                                                                       |
| Photos                 | User selects their own iCloud Shared Album from within Settings                                                                              |
| Spotify tokens         | Managed by Spotify SDK per user                                                                                                              |

<!-- editorconfig-checker-enable -->

There is no shared backend. All data lives either on Apple's infrastructure (CloudKit, iCloud) or in third-party
services under the user's own account. No other fork or family can read or write to your CloudKit container.

## Privacy

Sonas has no backend and contains no analytics or tracking. See the [Privacy Policy](PRIVACY.md) for what data each
integration uses and how to remove it.

## Use of speckit

This application was developed using Claude and GitHub's [spec-kit](https://github.com/github/spec-kit). Useful commands
are:

- `/speckit-constitution`: Create or update project governing principles and development guidelines.
- `/speckit-specify`: Define what you want to build (requirements and user stories).
- `/speckit-clarify`: Clarify underspecified areas.
- `/speckit-plan`: Create technical implementation plans with your chosen tech stack.
- `/speckit-tasks`: Generate actionable task lists for implementation.
- `/speckit-analyze`: Cross-artifact consistency & coverage analysis.
- `/speckit-implement`: Execute all tasks to build the feature according to the plan.

## What to build next

The following tasks are still open (not yet implemented).

### iOS Support

See `specs/001-family-command-center/tasks.md` for full details.

- **T086** — Run the quickstart checklist.
- **T091** — Memory profiling with Instruments. Once you have a real device, profile the app with Leaks + Allocations
  while all six panels are active. Target: ≤150 MB peak RSS.
