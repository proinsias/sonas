# Feature Specification: CarPlay Support

**Feature Branch**: `006-carplay-support` (no branch created; work goes to `main`)  
**Created**: 2026-12-09  
**Status**: Draft  
**Input**: User description: "CarPlay support. Sonas shows a driving-safe version of the family dashboard on the car's
CarPlay screen: where each family member is (and how long until they arrive), upcoming calendar events, and what is
playing. It must follow Apple's CarPlay rules for glanceable, minimal-interaction screens: no photo slideshow, no free
typing, no video. The spec must say which category the feature fits, and the risk that a family dashboard may not fit
any category Apple offers, what can only be verified in a real car or with real entitlement, and that development and
testing use the CarPlay simulator and a mock data store until then. Never log names or places."

## User Scenarios & Testing _(mandatory)_

### User Story 1 - See Where the Family Is While Driving (Priority: P1)

A driver connects their iPhone to the car. Sonas appears on the car screen. One tap opens a short list of family
members, each with a name, a place ("Home", "School") and, when known, how long until they arrive. The driver reads it
in a glance and keeps their eyes on the road. No typing and no scrolling through long lists is needed.

**Why this priority**: "Is everyone home yet?" and "Is anyone on their way?" are the questions a family asks in the car.
Family locations are the strongest reason to put Sonas on the car screen.

**Independent Test**: With the CarPlay simulator running and mock family data, open Sonas, open the family list, and
confirm each member shows a name, a place and an arrival estimate where one exists, with no more than the allowed number
of items on screen.

**Acceptance Scenarios**:

1. **Given** the phone is connected to CarPlay and family locations are available, **When** the driver opens the family
   list, **Then** each person is shown with a name, a place and, when they are travelling, a time until arrival.
2. **Given** a person's location is out of date or unavailable, **When** the list is shown, **Then** that person is
   labelled "Location unavailable" or "Last seen" using the same wording as the phone, never as if current.
3. **Given** more family members than fit on one screen, **When** the list opens, **Then** the most relevant people are
   shown first and the rest are reachable without free typing.
4. **Given** the car is moving, **When** the list is shown, **Then** it has no text entry, no images that change, and no
   content that needs reading for longer than a glance.

---

### User Story 2 - Next Events at a Glance (Priority: P2)

The driver opens "Today" and sees the next few calendar events: title, time and, if known, the place. If an event is
close, it is shown first with the time remaining.

**Why this priority**: Knowing what is next is the second most common reason to look at a family calendar in the car. It
is read-only and uses data the phone already has.

**Independent Test**: With mock calendar data in the simulator, confirm the next events are listed in time order, the
nearest event is first, and an empty day shows a clear "Nothing planned" message.

**Acceptance Scenarios**:

1. **Given** events later today, **When** the driver opens Today, **Then** the next events are listed in order with
   times, up to the allowed number of items.
2. **Given** an event starts within the hour, **When** Today opens, **Then** it is shown first with the time remaining.
3. **Given** no events remain today, **When** Today opens, **Then** it says nothing is planned and shows the next day
   with an event, if any.

---

### User Story 3 - See and Control What Is Playing (Priority: P3)

The driver opens "Now Playing" and sees what the family is listening to on Spotify, with the title and artist. Simple
controls (play, pause, next, previous) work from the car screen. There is no search, no browsing and no typing.

**Why this priority**: Controlling music from the car is the most familiar CarPlay use, but the car's own audio app
already does it. Sonas adds only what the family is playing together, so this is useful but not unique.

**Independent Test**: With mock Now Playing data, confirm the title and artist show, that the four controls change the
mock's state, and that nothing needing text entry is offered.

**Acceptance Scenarios**:

1. **Given** something is playing, **When** the driver opens Now Playing, **Then** the title and artist are shown with
   play, pause, next and previous controls.
2. **Given** nothing is playing, **When** Now Playing opens, **Then** it says nothing is playing and offers no controls
   that cannot work.
3. **Given** Spotify is not signed in, **When** Now Playing opens, **Then** it says to sign in on the phone, and does
   not ask for credentials on the car screen.

---

### User Story 4 - Safe and Calm When Things Go Wrong (Priority: P2)

When the phone loses its connection, the data is stale, the user is signed out, or sharing is off, the car screen shows
a short, plain message and a recovery hint, never a spinner that never ends or an error that needs reading.

**Why this priority**: A driver cannot debug a screen. A broken or confusing car screen is a safety problem, not only a
quality problem, and it is also a common reason Apple rejects CarPlay apps.

**Independent Test**: In the simulator, switch each data source to offline, signed out and empty, and confirm each shows
a single short message within two seconds and recovers without restarting when the source returns.

**Acceptance Scenarios**:

1. **Given** the phone is offline, **When** a screen opens, **Then** it shows the last known data labelled as out of
   date, or a short message if there is none.
2. **Given** a data source is empty (no family sharing set up, no calendar access), **When** its screen opens, **Then**
   it says what to do on the phone, in one sentence.
3. **Given** the phone reconnects, **When** the screen is open, **Then** it updates without the driver touching
   anything.

---

### Edge Cases

- The car screen is small, or the driver uses a different language: text is short, truncates cleanly, and works with
  large text sizes.
- The phone is locked: CarPlay still works from cached data and never asks to unlock on the car screen.
- The app is launched on CarPlay without having been opened on the phone first: it shows the "set up on your phone"
  message and not a blank screen.
- The driver disconnects mid-use and reconnects: the screen returns to the last place visited or the main list.
- A family member's name or place is very long: it is shortened, never wrapped over three lines.
- Two people with the same name: they are shown with enough detail to tell them apart.
- Calendar events marked private: only shown if the phone shows them; never exposed on the car screen when the phone
  hides them.
- The family circle is large: only the allowed number are shown, with a clear way to reach the rest.
- A family member has hidden their location from the driver: shown as "Location unavailable", identical to a person
  whose device is off.
- Another CarPlay app (maps, music) takes over the screen: Sonas pauses cleanly and resumes when asked.

## Requirements _(mandatory)_

### Functional Requirements

**Presentation**

- **FR-001**: Sonas MUST appear as an app on the car screen when the phone connects, with one home screen offering
  Family, Today and Now Playing.
- **FR-002**: The car screen MUST show only content designed for a glance: short lists, few items per screen, large
  text, no animation that changes while the car moves.
- **FR-003**: The car screen MUST NOT show photos or a slideshow, video, maps of family members, or any free text entry.
- **FR-004**: Every screen MUST be reachable and usable through the car's own controls (touch, knob, or voice, as the
  car offers), with no custom gestures.
- **FR-005**: The Family screen MUST list each person with a name, a place name and, when known, the time until they
  arrive.
- **FR-006**: Out-of-date or unavailable locations MUST be labelled with the same wording the phone uses, and MUST NOT
  be shown as current.
- **FR-007**: The Today screen MUST list the next events with title and time, nearest first, and say so plainly when
  there are none.
- **FR-008**: The Now Playing screen MUST show title and artist and offer play, pause, next and previous only.

**Data and behaviour**

- **FR-009**: The car screen MUST show data from the same sources as the phone, with no extra sign-in or setup on the
  car screen.
- **FR-010**: Data MUST refresh while the screen is open, without the driver touching anything, at the same interval the
  phone uses.
- **FR-011**: Privacy choices made for family sharing MUST apply on the car screen exactly as on the phone.
- **FR-012**: The car screen MUST NOT ask for credentials, permissions or any decision that needs reading. Anything like
  that is done on the phone, and the car says so.
- **FR-013**: When data is missing, signed out, empty or offline, each screen MUST show one short message and a hint,
  and MUST recover on its own.

**Privacy and safety**

- **FR-014**: Names and places MUST NOT appear in logs, crash reports or analytics.
- **FR-015**: The feature MUST NOT collect or send any location data beyond what Family sharing already does.
- **FR-016**: The car screen MUST show place names only, never street addresses or coordinates.

**Entitlement and verification**

- **FR-017**: The spec MUST state the CarPlay app category the feature fits, and what to do if Apple declines (see
  Assumptions).
- **FR-018**: The feature MUST be built and tested without the CarPlay entitlement, using the simulator and mock data,
  and MUST ship switched off in builds that lack the entitlement.
- **FR-019**: A build without the entitlement MUST start normally on the phone and show no CarPlay interface.
- **FR-020**: The checks that need a real car or a real entitlement (see Assumptions) MUST be kept in the feature's
  checklist so they are run once available.

### Key Entities _(include if feature involves data)_

- **Family entry**: A person as shown on the car screen: name, place label, arrival estimate (optional), freshness.
- **Event entry**: A calendar event as shown: title, time, optional place.
- **Playback state**: Title, artist, whether playing, and which controls are allowed.
- **Car screen state**: Which screen is open, and whether data is current, stale, empty, offline or signed out.

## Success Criteria _(mandatory)_

### Measurable Outcomes

- **SC-001**: From the car's home screen, a driver reaches any of Family, Today or Now Playing in one touch, and reads
  the answer within 2 seconds.
- **SC-002**: No screen shows more than 6 items at once, and none needs scrolling to see the most relevant item.
- **SC-003**: Every screen shows content or a short message within 2 seconds of opening, in each of the states: current,
  stale, empty, offline and signed out.
- **SC-004**: After connectivity returns, a screen that was showing an out-of-date or empty state updates within 30
  seconds without the driver touching anything.
- **SC-005**: Zero names or places appear in logs from a full test run on the simulator.
- **SC-006**: 100% of the screens and states above are covered by automated tests using mock data in the simulator.
- **SC-007**: A build without the entitlement starts and runs on all platforms and shows no CarPlay interface, with no
  crashes.
- **SC-008**: In a real car, a first-time user finds the Family list without help in under 15 seconds (checked once an
  entitlement exists).

## Assumptions

- **Category and entitlement**: Apple grants CarPlay apps through entitlements for a fixed set of app categories.
  Apple's CarPlay documentation (developer.apple.com/documentation/carplay) lists audio and video, turn-by-turn
  directions, messaging, VoIP calls, ordering food, vehicle-related tasks, and voice-based assistants. A family
  dashboard fits none of them cleanly. The nearest are vehicle-related tasks (the dashboard is about getting around)
  and, for Now Playing alone, audio. **There is a real risk that Apple declines a family dashboard.** The owner should
  expect to ask Apple, with a clear description, before spending much on this feature.
- **Fallback if declined**: If Apple will not grant a category that allows Family and Today, the fallback is Now Playing
  only (audio category), or not shipping CarPlay at all. The mock-based work is then wasted, so the plan stage should
  build in the order that keeps the most value if it stops early (Family first, since it is the reason to do this).
- **HomeView (deferred)**: Apple's documentation says the same CarPlay framework also serves "HomeView" screens (Apple's
  7-inch smart home display). A separate HomeView feature was drafted and dropped at the owner's request on 2026-12-09,
  until there is a device or clearer rules. The screens here are meant to be reusable if it returns.
- **Distribution to the owner's own family (TestFlight)**: The owner plans to use the app with their own family through
  TestFlight, not the App Store. Apple's documentation says CarPlay needs entitlements and a provisioning profile to run
  in a CarPlay environment, and a TestFlight build is signed with a provisioning profile, so the entitlement is still
  needed. TestFlight also needs a paid developer account. The author believes Apple reviews a CarPlay entitlement
  request by category whatever the distribution, but has not found Apple saying so for TestFlight. The owner should ask
  Apple.
- **Paid account**: The owner has no paid Apple Developer account. Requesting and holding a CarPlay entitlement needs
  one, so none of the real behaviour can be checked until then.
- **Development without the entitlement**: Development and automated tests use the CarPlay simulator in the iOS
  Simulator and the mock data stores already in the project. These show layout and behaviour, but not what Apple will
  accept or how a real car renders.
- **Family sharing dependency**: Family locations on the car screen depend on feature 005 for people on different Apple
  IDs. Until then, only people on the same Apple ID appear.
- **Out of scope**: Maps, turn-by-turn directions, photos, video, messaging, calls, voice commands of Sonas's own, and
  anything needing typing.

### Needs a real car or a real entitlement (cannot be verified in the simulator)

1. Apple grants an entitlement for the chosen category, and the app passes review with these screens.
2. The app appears on a real car's screen when the phone connects, on at least one wired and one wireless setup.
3. Text size, touch targets and layout on at least two real car screens of different sizes.
4. The knob, touch and voice controls of a real car all reach every screen.
5. Behaviour while the car is moving, including any restrictions the car applies on its own.
6. Connect, disconnect and reconnect, including when the phone is locked.
7. Another CarPlay app taking over the screen and handing it back.
8. No names or places in logs captured from a real device in a real car.
9. A first-time user finds the Family list in under 15 seconds.
