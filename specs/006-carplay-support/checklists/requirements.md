# Specification Quality Checklist: CarPlay Support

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

## Needs a real car or a real entitlement

Not part of the quality gate. These cannot be run until Apple grants an entitlement.

- [ ] Apple grants an entitlement for the chosen category and the app passes review
- [ ] App appears on a real car screen, wired and wireless
- [ ] Layout on two real car screens of different sizes
- [ ] Knob, touch and voice controls reach every screen
- [ ] Behaviour while the car is moving
- [ ] Connect, disconnect and reconnect, including a locked phone
- [ ] Another CarPlay app takes over the screen and hands it back
- [ ] No names or places in logs captured from a real device
- [ ] A first-time user finds the Family list in under 15 seconds

## Notes

- Self-reviewed by the author in one pass. A first draft had FR-016 contradicting the locked-phone edge case; it now
  requires place names only, never addresses or coordinates.
- The category risk is the main finding. Apple's CarPlay documentation (checked 2026-12-09 through Context7) lists audio
  and video, turn-by-turn directions, messaging, VoIP, food ordering, vehicle-related tasks and voice-based assistants.
  A family dashboard fits none cleanly. The owner should ask Apple before investing much.
- Defaults chosen without the owner: at most 6 items per screen, 2-second display budget, 30-second recovery.
