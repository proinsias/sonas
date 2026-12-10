# Specification Quality Checklist: visionOS Support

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

## Needs a real Apple Vision Pro

Not part of the quality gate. These cannot be run until a headset exists.

- [ ] iPad app and native app run on a real headset with every panel working
- [ ] Eye targeting and pinch accuracy on real controls, including small list rows
- [ ] Text comfort at the default window distance in several rooms and lighting conditions
- [ ] Contrast of glass materials over real surroundings
- [ ] Performance, smoothness and heat over a 15-minute session
- [ ] Moving the window, switching apps and resuming
- [ ] System sign-in surfaces for Google, Todoist and Spotify
- [ ] Several headsets in one household
- [ ] No names or places in logs captured from a real device

## Notes

- Self-reviewed by the author in one pass. A first draft had a vague "nothing flickers over ten minutes" scenario; it
  now says nothing moves, reloads or loses its scroll position when data is unchanged.
- That a compatible iPad app runs on Vision Pro is now confirmed by Apple's documentation, not by running Sonas. The
  owner downloaded the visionOS simulator, but the author's sandbox could not see it, so Sonas has not been run there.
  Running the iPad app in the "Designed for iPad" destination is the first thing to do when planning starts.
- Defaults chosen without the owner: the ornament is optional, no volume or immersive space, 15-minute comfort check,
  3-second open time.
