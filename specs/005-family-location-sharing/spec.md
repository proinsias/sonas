# Feature Specification: Family Location Sharing Across Apple IDs

**Feature Branch**: `005-family-location-sharing` (no branch created; work goes to `main`)  
**Created**: 2026-12-09  
**Status**: Draft  
**Input**: User description: "Family location sharing across Apple IDs. Today the Family panel stores each person's
location in a space that belongs to one Apple ID, so family members with their own Apple IDs can never see each other.
Specify sharing so people with different Apple IDs can see each other's locations: invitations, a screen to invite,
accept and remove people, a choice of who sees whose location, migration of the existing per-person records, and what
the Family panel shows before anyone has joined. Platforms: iPhone, iPad, Mac, Apple TV (view only), Apple Watch (via
the phone). A paid Apple Developer account is not available yet, so the spec must say what can only be verified with two
real Apple IDs on real devices, and the work must use a fake store until then. Never log names or places."

## User Scenarios & Testing _(mandatory)_

### User Story 1 - Invite a Relative and See Each Other (Priority: P1)

A person opens the Family panel, chooses to invite someone, and sends them an invitation through the usual Apple sharing
sheet (Messages, Mail or AirDrop). The relative, who has a different Apple ID, opens the invitation on their own device,
accepts, and from then on both people see each other in the Family panel with their name and current place.

**Why this priority**: This is the whole point of the Family panel. Today it only works for devices signed in to one
Apple ID, so for a real family it shows nothing useful. Every other story builds on two people being connected.

**Independent Test**: With two Apple IDs on two devices, one person invites the other, the other accepts, and each
device lists the other person with a place name. A fake shared store covers the same flow in automated tests without
real accounts.

**Acceptance Scenarios**:

1. **Given** two people with different Apple IDs who have never connected, **When** the first sends an invitation and
   the second accepts it, **Then** each person's Family panel shows the other person's name and place.
2. **Given** an invitation has been sent, **When** the invited person has not yet accepted, **Then** the sender sees
   that person listed as "Invited" and no location is shown for them.
3. **Given** two people are connected, **When** one of them moves to a new place, **Then** the other sees the new place
   without reopening the app, within the same interval the panel uses today.
4. **Given** a person was invited, **When** they decline or ignore the invitation, **Then** no location is shared in
   either direction and the sender can resend or cancel the invitation.

---

### User Story 2 - Before Anyone Has Joined (Priority: P2)

A person who has just installed Sonas, or whose family has not joined yet, opens the Family panel. Instead of an empty
list or an error, the panel explains what Family does in one sentence and offers one clear action: invite someone. Their
own devices signed in to the same Apple ID still appear, as they do today.

**Why this priority**: Every new household starts here. Without a clear first step the panel looks broken, and the
invite action from Story 1 would not be found.

**Independent Test**: Launch with no connected people and confirm the panel shows the explanation and the invite action,
and that nothing about other people is shown.

**Acceptance Scenarios**:

1. **Given** nobody else has joined, **When** the Family panel opens, **Then** it shows a short explanation and an
   invite action, not an error.
2. **Given** the person has several devices on one Apple ID, **When** the Family panel opens, **Then** they appear once,
   not once per device.
3. **Given** iCloud is unavailable (signed out, restricted, or not set up), **When** the Family panel opens, **Then** it
   says sharing needs iCloud and what to do about it.

---

### User Story 3 - Choose Who Sees My Location (Priority: P2)

Each person controls their own privacy. For every other person in the family, they can choose whether that person may
see their location. They can also pause all sharing at once, for example while visiting somewhere private, without
removing anyone.

**Why this priority**: Sharing a live location with other people is sensitive. People will only join if they stay in
control, and a mistake here is a privacy failure, not a bug.

**Independent Test**: With three connected people, person A hides their location from person B only. B sees A as
unavailable, C still sees A, and A still sees both. Pausing hides A from everyone until resumed.

**Acceptance Scenarios**:

1. **Given** A, B and C are connected, **When** A stops sharing with B, **Then** B no longer sees A's location and C
   still does.
2. **Given** A has stopped sharing with B, **When** B opens the Family panel, **Then** B sees A as "Location
   unavailable", exactly as for a person whose device is off, and cannot tell whether A hid their location.
3. **Given** A pauses all sharing, **When** anyone opens the Family panel, **Then** A shows as "Location unavailable" to
   everyone, no place is shown, and A's own view of the others is unchanged.
4. **Given** sharing was paused or hidden, **When** A turns it back on, **Then** the people allowed to see A see the
   current place, not the place from before the pause.
5. **Given** a person has just joined, **When** nothing else is chosen, **Then** the default is stated clearly on the
   screen before they accept, so nobody shares by accident.

---

### User Story 4 - Remove Someone or Leave (Priority: P3)

A person can remove someone from their family circle, and anyone can leave a circle they joined. Afterwards the removed
or departed person no longer sees any location from the circle, and the circle no longer sees theirs.

**Why this priority**: Relationships and households change. People must be able to undo a connection promptly, but this
follows the main flow.

**Independent Test**: With two connected people, one removes the other. Both panels update, and neither can see the
other's location any more.

**Acceptance Scenarios**:

1. **Given** A and B are connected, **When** A removes B, **Then** B stops seeing A, and A stops seeing B, within a
   minute when both are online.
2. **Given** B is offline when A removes them, **When** B comes back online, **Then** B no longer sees A, and no old
   location from A remains on B's device.
3. **Given** B joined A's circle, **When** B leaves, **Then** A's panel no longer lists B, and B's data is no longer
   visible to anyone in the circle.
4. **Given** a person was removed, **When** they are invited again later, **Then** they start from a fresh invitation
   with the same defaults as any new member.

---

### User Story 5 - Upgrade Without Losing Anything (Priority: P3)

A person who already uses the Family panel with their devices on one Apple ID updates Sonas. Their devices keep
appearing once each, their name and place carry over, and they are not asked to set anything up again. No duplicate
people appear, and nothing they had is lost.

**Why this priority**: Existing data must survive the change. The number of affected people is likely small today, but a
migration that duplicates or drops records would be hard to repair afterwards.

**Independent Test**: Start from a store holding the old per-person records, run the upgrade, and confirm each person
appears once with the same name and place, in the same number as before.

**Acceptance Scenarios**:

1. **Given** the old single-Apple-ID records exist, **When** the new version first starts, **Then** each person still
   appears exactly once, with the same name and place.
2. **Given** the upgrade has run once, **When** it would run again (a second launch, or a second device), **Then** it
   changes nothing and creates no duplicates.
3. **Given** the upgrade fails part-way (offline, or the app is closed), **When** the app next starts, **Then** it
   resumes and finishes, and no one is left half-moved.

---

### User Story 6 - See the Family on Apple TV and Apple Watch (Priority: P3)

The Apple TV shows the family's places, view only: there is no invite, remove or privacy control on the TV. The Apple
Watch shows the same people through the paired phone, with no sharing controls of its own.

**Why this priority**: The TV and the watch are glanceable displays. They need the data but not the controls, and they
depend on the phone-side flow working first.

**Independent Test**: Connect two people on phones, then confirm the TV (signed in to one of the Apple IDs) and the
watch both list the other person, and that neither offers a way to change sharing.

**Acceptance Scenarios**:

1. **Given** the Apple TV is signed in to an Apple ID that is connected to a family circle, **When** the Family panel
   opens, **Then** it lists the people that Apple ID is allowed to see.
2. **Given** the TV shows the Family panel, **When** a person on it changes their sharing choices, **Then** the TV
   reflects it without any action on the TV.
3. **Given** the Apple TV has no connected Apple ID, **When** the Family panel opens, **Then** it says how to set up
   sharing on a phone, not an error.
4. **Given** an iPhone is paired with an Apple Watch, **When** the circle changes, **Then** the watch shows the new
   people after the phone next syncs with it.

---

### Edge Cases

- A person invites someone who has no Apple ID or iCloud: the invitation cannot be accepted, and the sender is told it
  is still pending, not that it failed silently.
- The same person is invited twice, or accepts on two of their devices: they appear once.
- An invitation is never accepted: it expires after a stated period and the sender can resend it.
- A person is invited into a second circle while already in one: the app explains the limit and offers to leave the
  first circle or decline the new one (see Assumptions).
- A person denies location permission on their own device: they are listed to others as "Location unavailable" and are
  not shown with an old place as if it were current.
- A shared location grows old (a device is off, or has no connection): it is shown as out of date, using the existing
  fresh, stale and very stale labels, never as current.
- A person changes their name: everyone in the circle sees the new name the next time the panel updates.
- The person who created the circle leaves or deletes their Apple ID: the remaining people keep their connections or are
  told clearly that the circle has ended, and no one is left seeing a frozen location.
- Two people remove each other at the same moment: the result is a clean removal with no leftover access.
- The Apple TV is signed in to an Apple ID that no one invited: it shows the "not set up" state and no locations.
- A very large circle: the panel stays usable up to the stated limit and refuses further invitations beyond it.

## Requirements _(mandatory)_

### Functional Requirements

**Connecting people**

- **FR-001**: People using different Apple IDs MUST be able to see each other's name and place in the Family panel once
  both have agreed to connect.
- **FR-002**: A person MUST be able to invite someone from the Family panel through the platform's standard sharing
  options, without typing an Apple ID.
- **FR-003**: An invited person MUST be able to accept or decline, and MUST see who invited them and what will be shared
  before they accept.
- **FR-004**: The sender MUST see each invitation's state: invited, joined, declined or expired, and MUST be able to
  cancel or resend a pending invitation.
- **FR-005**: No location MUST be shared in either direction until an invitation has been accepted.

**Choosing who sees what**

- **FR-006**: Each person MUST be able to choose, for every other person in the circle, whether that person may see
  their location.
- **FR-007**: Each person MUST be able to pause all sharing at once and resume it, without removing anyone.
- **FR-008**: A person's choices MUST apply only to who sees their own location, never to what they see of others.
- **FR-009**: A person hidden from a viewer, a person who has paused sharing, and a person whose location is simply
  unavailable MUST look identical to that viewer ("Location unavailable"), so the viewer cannot tell which it is.
- **FR-010**: The default sharing choice for a new member MUST be shown before they accept, and MUST be changeable at
  any time afterwards.

**Removing and leaving**

- **FR-011**: A person MUST be able to remove someone from their circle, and MUST be able to leave a circle they joined.
- **FR-012**: After a removal or departure, the removed person MUST lose access to the other person's location, and the
  previously shared locations MUST disappear from their device once it is next online.
- **FR-013**: A removed person MUST be able to be invited again, as a new member.

**Panel states**

- **FR-014**: Before anyone else has joined, the Family panel MUST show a short explanation and an invite action instead
  of an empty list or an error.
- **FR-015**: A person with several devices on one Apple ID MUST appear once.
- **FR-016**: When iCloud is unavailable, the panel MUST say that sharing needs iCloud and how to fix it.
- **FR-017**: Locations that are out of date MUST be labelled as such, using the existing freshness labels, and MUST NOT
  be shown as current.
- **FR-018**: Location updates from a connected person MUST reach the others without a manual refresh, within the same
  interval the Family panel already uses.

**Existing data**

- **FR-019**: People who already have per-person location records MUST keep appearing once each after the upgrade, with
  the same name and place, and MUST NOT need to set anything up again.
- **FR-020**: The upgrade MUST be safe to run more than once, from more than one device, and after an interruption,
  without creating duplicates or losing records.

**Other platforms**

- **FR-021**: Apple TV MUST show the people its signed-in Apple ID is allowed to see, view only, with no invite, remove
  or privacy controls.
- **FR-022**: Apple Watch MUST show the same people through the paired phone, with no sharing controls of its own.
- **FR-023**: iPhone, iPad and Mac MUST offer the full set of controls: invite, accept, choose who sees what, pause,
  remove and leave.

**Privacy and safety**

- **FR-024**: Names and places MUST NOT appear in logs, crash reports or analytics on any platform.
- **FR-025**: A person MUST be able to stop all sharing and remove all of their shared data from the circle at any time.

**Verification without a paid account**

- **FR-026**: Every behaviour above MUST be covered by automated tests that use a fake in-memory store standing in for
  the real shared storage, so the logic is checked without real accounts.
- **FR-027**: The work MUST ship behind the same off switch the Family panel has today, so a build without the paid
  account's capabilities still runs and shows the "iCloud unavailable" state.
- **FR-028**: The spec's list of checks that need real accounts (see Assumptions) MUST be kept in the feature's
  checklist, so they are run once the paid account exists, not forgotten.

### Key Entities _(include if feature involves data)_

- **Family circle**: The set of people who have agreed to share locations with each other. Has a creator and up to the
  stated number of members.
- **Member**: A person in a circle. Has a display name, a joined state, and zero or more devices. Appears once however
  many devices they have.
- **Invitation**: An offer to join a circle. Has a sender, a state (invited, joined, declined, expired) and an expiry.
- **Sharing choice**: For one member and one other member, whether the other may see the first's location. Also holds
  the member's pause switch.
- **Location record**: A member's latest name, place name and time. One per member, replaced in place. Includes
  coordinates only where the app already stores them for the map.

## Success Criteria _(mandatory)_

### Measurable Outcomes

- **SC-001**: Two people with different Apple IDs go from "never connected" to "seeing each other's place" in under
  three minutes, including sending and accepting the invitation.
- **SC-002**: After a connected person moves, the other person sees the new place within 60 seconds while both are
  online.
- **SC-003**: After a removal or a "stop sharing" choice, the affected person stops seeing the location within 60
  seconds while online, and after the next launch if they were offline.
- **SC-004**: After the upgrade, 100% of existing people appear exactly once, and zero duplicate people appear after any
  number of launches or devices.
- **SC-005**: A new person finds the invite action on the Family panel without help in under 30 seconds, measured with
  at least five first-time users.
- **SC-006**: Zero names or places appear in logs, checked by searching the logs of a full test run for the test data.
- **SC-007**: 100% of the requirements above have an automated test using the fake store, and 100% of the checks listed
  under "Needs real accounts" are written as steps a person can run.
- **SC-008**: A build without the paid account's capabilities starts, shows the "iCloud unavailable" state on the Family
  panel, and crashes in none of the five platforms.

## Assumptions

- **Platform mechanism**: Sharing uses Apple's iCloud record sharing (an owner shares a space and invites people by
  link). This replaces the current single-Apple-ID storage. It is a platform constraint rather than a design choice, and
  the plan will settle the details.
- **Apple ID based, not Family Sharing based**: A person need not be in the same Apple Family Sharing group. Anyone with
  an Apple ID can be invited.
- **One circle per person**: A person belongs to one circle at a time in the first version. Several circles are out of
  scope.
- **Circle size**: Up to 10 people. The limit is stated on the invite screen. This is a default, not a measured need.
- **Default sharing choice**: New members share with everyone in the circle, stated clearly before they accept, and each
  person can change it at any time. The alternative, sharing with nobody until chosen, is safer but makes the panel look
  empty. This default should be confirmed with the owner before planning.
- **Invitation lifetime**: A pending invitation expires after 7 days. Default, not from the owner.
- **Apple TV**: The TV shows what its signed-in Apple ID is allowed to see. A TV signed in to a shared household Apple
  ID, or to nobody, is a supported "not set up" or "set up by one of the family" case. It cannot accept an invitation
  itself.
- **Apple Watch**: The watch relies on the phone for data and for all controls. No standalone sharing.
- **Out of scope**: Location history, geofence alerts, children's accounts and parental controls, sharing with people
  who have no Apple ID, and sharing outside iCloud.
- **Existing data**: The current records are one per person, named after the person's iCloud user record. Because iCloud
  has never run for this project (no paid account), the number of existing records is probably zero, so the upgrade path
  must be correct but is expected to rarely run.
- **Paid account**: The owner has no paid Apple Developer account yet. Until they do, this feature is built and tested
  against the fake store, and the real iCloud behaviour is unverified.
- **Never log names or places**: Applies to every platform, in line with the project's existing rule.

### Needs real accounts (cannot be verified without two Apple IDs on real devices)

These cannot be checked with the fake store or the simulator, and are written as steps to run once a paid account
exists. Each is to be recorded in the feature's checklist.

1. An invitation sent from one real Apple ID is received and accepted by a second real Apple ID, and both then see each
   other.
2. A location change on one device appears on the other within 60 seconds, including after the receiving app was in the
   background.
3. A removed person loses access, including when their device was offline at the time.
4. "Stop sharing with one person" hides the location from that person but not from a third.
5. The upgrade from the old per-person records, on a real container that already holds them.
6. The invitation link opens the app (or the App Store page) correctly from Messages, Mail and AirDrop.
7. The Apple TV signed in to a real Apple ID shows the right people, and one signed in to nobody shows the "not set up"
   state.
8. The watch shows the same people after the phone syncs.
9. The "iCloud unavailable" states for signed-out and restricted accounts on a real device.
10. No names or places appear in logs captured from a real device.
