# Specification Quality Checklist: Family Location Sharing Across Apple IDs

**Purpose**: Validate specification completeness and quality before proceeding to planning  
**Created**: 2026-12-09  
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Needs real accounts

Not part of the quality gate. These are the checks the spec lists under "Needs real accounts" and that nobody can run
until the owner has a paid Apple Developer account and two Apple IDs on real devices.

- [ ] Invitation sent from one Apple ID is accepted by another, and both see each other
- [ ] Location change appears on the other device within 60 seconds, including from the background
- [ ] Removed person loses access, including when their device was offline
- [ ] "Stop sharing with one person" hides from that person but not from a third
- [ ] Upgrade from old per-person records on a real container that holds them
- [ ] Invitation link opens correctly from Messages, Mail and AirDrop
- [ ] Apple TV signed in to a real Apple ID shows the right people; signed in to nobody shows "not set up"
- [ ] Watch shows the same people after the phone syncs
- [ ] "iCloud unavailable" states for signed-out and restricted accounts on a real device
- [ ] No names or places in logs captured from a real device

## Notes

- Self-reviewed by the author on 2026-12-09, in one pass. A first draft had one contradiction (User Story 3 said a
  hidden person looked different from a paused one, FR-009 said viewers must not be able to tell); it was fixed so
  hidden, paused and unavailable all show "Location unavailable".
- "No implementation details" is a judgement call. The Assumptions name Apple's iCloud record sharing because the owner
  asked for it, and FR-026 to FR-028 name a fake store and an off switch because the owner asked for testing without a
  paid account. Neither is in the user stories or success criteria.
- Defaults chosen without the owner (circle size 10, invitation lifetime 7 days, new members share with everyone in the
  circle, one circle per person) are listed in the spec's Assumptions. The default sharing choice is the one that most
  needs the owner's confirmation before planning.
