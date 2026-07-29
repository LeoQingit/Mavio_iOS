# Refactor the recording-guide SwiftUI view to the Lanhu design

Status: complete
Labels: ios, recording, ui
Priority: P1
Phase: 3 — view implementation
Depends on: `docs/superpowers/issues/2026-07-29-ios-recording-guide-assets-and-layout.md`
Source: Lanhu project `08b10451-dcea-49e4-8a02-60fec2c17ffc`

## Goal

Render the confirmed three-page design using the phase-1 state model and phase-2
assets/layout contract.

## Scope

- Keep background, status area, Close, title position, and indicator container
  fixed while page content crossfades.
- Morph indicator segment widths/colors over the same 0.25-second `easeInOut`.
- Lock all guide interactions during page and exit transitions.
- Make the complete Skip visual frame clickable without increasing its frame.
- Apply 0.1-second `easeInOut` pressed opacity of 80% to active buttons, Close,
  and Skip. Do not add scale, shadow, spring, or pressed color variants.
- Keep disabled Back visually unchanged and noninteractive.
- Use `Start` from Home and `Done` from Profile with the confirmed shared style.
- Preserve the existing 0.2-second full-screen exit fade.

## Acceptance criteria

- [x] All three pages match the frozen visual and interaction contracts.
- [x] Indicator is fixed in place and morphs without a whole-view fade.
- [x] Content, title copy, and bottom actions crossfade without slide or scale.
- [x] Rapid input cannot skip pages, double-complete, or toggle Skip in flight.
- [x] Skip's entire 122×20 visual frame and no larger area is clickable.
- [x] Existing Home/Profile completion and Close behavior remain unchanged.
- [x] Focused view/flow tests and an iOS Simulator build pass.

## Review focus

Animation ownership, hit testing, accessibility, small-screen collisions, and
behavioral regressions hidden inside visual refactoring.

## Completion notes

- Replaced the legacy tripod/guideline/reminder views with the three semantic
  Lanhu SVG card groups and badges using the phase-2 physical-coordinate layout.
- Kept Close and the three-segment indicator fixed while title, cards, and bottom
  actions crossfade for 0.25 seconds; segment frames and colors morph in place.
- Added the disabled first-page Back button, Home `Start` / Profile `Done`,
  exact 122×20 Skip toggle, pressed opacity, accessibility identifiers, and
  transition-wide interaction locking.
- Removed the obsolete immediate Skip action and all unused legacy guide layout
  and rendering APIs. The shared landscape edge helper remains because
  `CameraLayout` still uses it.

## Verification

- Generic iOS Simulator build:
  `xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -derivedDataPath /tmp/mavio-phase3-derived build CODE_SIGNING_ALLOWED=NO`
  — succeeded.
- Focused layout, flow, and hosted-view tests:
  `xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' -derivedDataPath /tmp/mavio-phase3-derived test CODE_SIGNING_ALLOWED=NO -only-testing:MavioTests/RecordingGuideLayoutTests -only-testing:MavioTests/RecordingFlowTests -only-testing:MavioTests/MavioUITests/testRecordingGuidePagesLoadInHostingController`
  — succeeded; result bundle:
  `/tmp/mavio-phase3-derived/Logs/Test/Test-Mavio-2026.07.29_17-57-57-+0800.xcresult`.
