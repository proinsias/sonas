# sonas Development Guidelines

Auto-generated from all feature plans. Last updated: 2026-04-07

## Active Technologies

- Swift 5.10 / SwiftUI, iOS 18+ (minimum deployment target: iOS 17 for SwiftData) + WeatherKit, EventKit, PhotoKit,
  CoreLocation, CloudKit, GoogleSignIn-iOS SDK, Google Calendar REST API v3, Todoist REST API v2, Spotify iOS SDK
  (SpotifyiOS), CoreImage (QR), SwiftData, BackgroundTasks, UserNotifications

## Git Workflow

Direct commits to `main` are the standard workflow for this repo. The global rule "never commit directly to `main`" does
not apply here.

## Commands

## Add commands for Swift 5.10 / SwiftUI, iOS 18+ (minimum deployment target: iOS 17 for SwiftData)

## Code Style

Swift 5.10 / SwiftUI, iOS 18+ (minimum deployment target: iOS 17 for SwiftData): Follow standard conventions

## Recent Changes

- Added Swift 5.10 / SwiftUI, iOS 18+ (minimum deployment target: iOS 17 for SwiftData) + WeatherKit, EventKit,
  PhotoKit, CoreLocation, CloudKit, GoogleSignIn-iOS SDK, Google Calendar REST API v3, Todoist REST API v2, Spotify iOS
  SDK (SpotifyiOS), CoreImage (QR), SwiftData, BackgroundTasks, UserNotifications

<!-- SPECKIT START -->

For additional context about technologies to be used, project structure, shell commands, and other important
information, read the current plan at `specs/004-tvos-support/plan.md`.

<!-- SPECKIT END -->

<!-- MANUAL ADDITIONS START -->

## Build, test and lint

Run `mise install` once. Building and testing need Xcode on a Mac; `project.yml` is generated from
`project.yml.template` (see the README), then `xcodegen generate`.

| Command                     | What it does                                                      |
| --------------------------- | ----------------------------------------------------------------- |
| `mise run tests-unit-ios`   | Unit and contract tests (Swift Testing) on an iOS Simulator       |
| `mise run tests-unit-mac`   | Builds the Mac app and runs the Mac-only unit tests               |
| `mise run tests-unit-watch` | watchOS compile check                                             |
| `mise run tests-ui-ios`     | UI tests on an iOS Simulator (also `tests-ui-mac`, `tests-ui-tv`) |
| `mise run tests-ui-ipad`    | The iPad layout UI tests on an iPad Simulator                     |
| `mise run tests`            | Everything, one task at a time                                    |
| `mise run coverage-ios`     | Coverage gate (`.ci/check-coverage.sh`) on the last iOS unit run  |
| `mise run lint`             | All pre-commit hooks (`prek run --all-files`)                     |

Linting works without Xcode, including on Linux, with the release binaries of the pinned versions (`swiftformat` and
`swiftlint` in `.mise.toml`; keep SwiftLint's version there in step with its `rev` in `.pre-commit-config.yaml`):

```sh
swiftformat --lint .                 # formatting, as the swiftformat hook checks it
swiftlint lint --strict --no-cache   # warnings fail, as in CI
```

On Linux SwiftLint skips the rules that need SourceKit (custom rules, `multiline_function_chains`,
`literal_expression_end_indentation`, `statement_position`); CI's Lint job runs them.

Swift Testing test names are backticked sentences that start with a lower-case letter and say what is set up, what
happens and what should result (given/when/then in prose), for example
`` `a cancelled caller does not leave the project list failed` ``. SwiftLint's `identifier_name` rejects a name that
starts with a capital letter; nothing lints the wording, so reviews check it. New Swift files under `Sonas/` are picked
up by XcodeGen; check `project.yml.template` for which targets include a folder (the Apple TV and Watch targets include
only parts of `Sonas/`).

<!-- MANUAL ADDITIONS END -->
