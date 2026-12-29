# Privacy Policy

_Effective date: 2026-12-14_

Sonas is an open-source family dashboard for iPhone, iPad, Mac, Apple TV and Apple Watch. This policy explains what data
the app reads, where that data goes, and how you can remove it. It describes the code in this repository.

## Contents

<!--
Table of contents updated via:
uvx --from md-toc md_toc --in-place github -- PRIVACY.md
-->
<!--TOC-->

- [Privacy Policy](#privacy-policy)
  - [Contents](#contents)
  - [The short version](#the-short-version)
  - [Data Sonas uses](#data-sonas-uses)
  - [Google user data](#google-user-data)
  - [Where data is stored](#where-data-is-stored)
  - [Who else receives data](#who-else-receives-data)
  - [Your choices and deleting your data](#your-choices-and-deleting-your-data)
  - [Children](#children)
  - [If you build or distribute your own copy](#if-you-build-or-distribute-your-own-copy)
  - [Changes to this policy](#changes-to-this-policy)
  - [Contact](#contact)

<!--TOC-->

## The short version

- Sonas has **no backend server**. The maintainers do not receive, store or see your data.
- Sonas contains **no analytics, advertising or tracking code**, and it does not sell or share your data.
- Everything the app shows is fetched directly from your device to the service that holds it (Apple, Google, Todoist,
  Spotify, Open-Meteo), using accounts and tokens that you provide.
- Credentials stay in your device Keychain, and your location is stored only in your own private iCloud.

## Data Sonas uses

Each item below is used only to show the dashboard panel that needs it.

<!-- editorconfig-checker-disable -->

| Data                                                   | Why                                                  | Where it goes                                                                             |
| ------------------------------------------------------ | ---------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| Your iPhone's location                                 | Show where each family member is                     | Your private iCloud (CloudKit) container, read by your other devices on the same Apple ID |
| Display name you enter                                 | Label your location in the Family panel              | The same iCloud container                                                                 |
| Home location (a place you pick)                       | Weather, and the "At home" label                     | Apple (WeatherKit, MapKit) and Open-Meteo, as coordinates only                            |
| Calendar events (iCloud/on-device via EventKit)        | Show upcoming events                                 | Stays on your device                                                                      |
| Calendar events (Google Calendar)                      | Show upcoming events                                 | Fetched from Google to your device; see [Google user data](#google-user-data)             |
| Todoist API token, project and task names, completions | Show tasks, and mark one complete when you tap it    | Todoist; the token stays in your Keychain                                                 |
| Spotify account link, the track currently playing      | Show what is playing                                 | Spotify; the refresh token stays in your Keychain                                         |
| A Spotify Jam link you share to Sonas                  | Show the Jam QR code                                 | Your Keychain, which syncs through iCloud Keychain; it expires after six hours            |
| Photos from an album you choose                        | Slideshow                                            | Read from your Photos library on the device; never uploaded                               |
| The Spotify client ID you enter in Settings            | Let the app sign in under your own developer account | Your Keychain, which syncs through iCloud Keychain                                        |

<!-- editorconfig-checker-enable -->

Sonas asks for permission before it reads your location, calendars, photos or notifications. You can refuse or revoke
any of these in system settings, and the other panels keep working.

## Google user data

Sonas can show your Google Calendar events. When you choose **Connect Google Calendar**, you sign in with Google and
grant one scope:

- `https://www.googleapis.com/auth/calendar.readonly`: **read-only** access to your calendars and events.

How Sonas handles that data:

- Events are fetched on your device and shown in the Calendar panel. They are kept in an on-device cache.
- Sonas never changes, creates or deletes anything in your Google Calendar.
- Sonas does not send Google data to the maintainers or to any other third party, and does not use it for advertising or
  to build profiles.
- The OAuth refresh token is stored in your Keychain. It is also synced through your own iCloud Keychain so that your
  Apple TV can show the same calendar.
- No person reads your Google data. It is processed by the app on your devices.

Sonas's use and transfer to any other app of information received from Google APIs will adhere to the
[Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the
Limited Use requirements.

You can disconnect Google Calendar in Sonas Settings at any time. You can also remove Sonas's access from your Google
account's permissions page at <https://myaccount.google.com/permissions>.

## Where data is stored

- **On your device:** a cache of weather, tasks, events and photo thumbnails, kept so the dashboard opens quickly. It is
  not synced to iCloud and is removed when you delete the app.
- **Keychain:** your Todoist token, Google and Spotify refresh tokens, and the Spotify client ID you enter. These are
  saved to a shared Keychain group, and sync across your own devices through iCloud Keychain so your Apple TV works
  without extra setup.
- **Your private iCloud (CloudKit):** your iPhone's latest location and display name, so your iPad, Mac and Apple TV on
  the same Apple ID can show them. Only the iPhone saves a location there; the other devices only read it. The container
  belongs to your own Apple Developer account and is not accessible to the maintainers.
- **Apple Watch:** a snapshot of the dashboard is passed from the iPhone to the watch over the system's
  WatchConnectivity.

## Who else receives data

Sonas talks only to the services you set up, and each handles data under its own privacy policy:

- **Apple** (WeatherKit, MapKit, iCloud, CloudKit): [Apple Privacy Policy](https://www.apple.com/legal/privacy/). Your
  home coordinates are sent to WeatherKit for weather. Place searches and reverse geocoding use Apple's services.
- **Open-Meteo** (air quality): receives the home coordinates in each request, and does not need an account or API key.
  See [Open-Meteo's terms](https://open-meteo.com/en/terms).
- **Google** (Calendar): [Google Privacy Policy](https://policies.google.com/privacy).
- **Todoist**: [Todoist Privacy Policy](https://todoist.com/privacy).
- **Spotify**: [Spotify Privacy Policy](https://www.spotify.com/legal/privacy-policy/).

Sonas does not send data to anyone else.

## Your choices and deleting your data

- **Disconnect** Google Calendar, Todoist or Spotify in Sonas Settings. This removes the stored token from your
  Keychain.
- **Revoke access** at the source: your Google account permissions page, your Spotify account's connected apps, or
  Todoist's integrations settings (regenerate the API token).
- **Stop location sharing** by turning off Location access for Sonas in your iPhone's settings.
- **Delete everything on a device** by deleting the app. Records Sonas saved to your private iCloud container can be
  removed from your iCloud storage settings.

## Children

Sonas is a household tool that an adult sets up. It is not directed at children, and it collects no data from children
beyond what an adult puts into the app for their own household.

## If you build or distribute your own copy

Sonas is open source, so you can build it with your own Apple, Google and Spotify developer accounts. The maintainers
operate no service for it. If you distribute a build to other people, you are responsible for your own privacy policy,
and you can adapt this one as a starting point.

## Changes to this policy

Changes are made through commits to this file, and the effective date at the top is updated. The Git history shows
exactly what changed.

## Contact

Questions or concerns about privacy: open an issue at <https://github.com/proinsias/sonas/issues>.
