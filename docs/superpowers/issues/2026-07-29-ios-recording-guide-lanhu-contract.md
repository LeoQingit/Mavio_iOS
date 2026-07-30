# Freeze the three-page recording-guide contract

Status: complete
Labels: ios, recording, ui
Priority: P1
Phase: 1 — behavior contract
Depends on: None
Source: Lanhu project `08b10451-dcea-49e4-8a02-60fec2c17ffc`

## Goal

Replace the existing four-step guide model with the confirmed three-page flow
without changing how Home, Profile, Camera, orientation, or exit routing behave.

## Confirmed behavior

- Pages are `Mount it high`, `Fill the frame`, and `For better results`.
- Page 1 exposes disabled Back and active Next; page 2 exposes Back and Next;
  page 3 exposes Back and Start from Home or Done from Profile.
- Pages change only through buttons. Page transitions are 0.25-second
  `easeInOut` crossfades with interaction locked.
- Home uses the persisted skip value to bypass the guide. Profile always opens
  the guide.
- The final-page checkbox starts from the persisted skip value.
- Home Start and Profile Done persist the checkbox's exact value.
- Close discards unsaved checkbox changes and preserves the existing source
  return behavior.
- Home Start enters Camera while keeping landscape and the existing camera
  initialization. Profile Done and Close restore portrait and return to source.
- Exit keeps the existing 0.2-second full-screen fade and does not overlap a
  page transition.

## Scope

- Update the page/state model and recording-guide persistence behavior.
- Update focused flow/store/layout contract tests.
- Do not redesign the SwiftUI hierarchy or import visual assets in this phase.

## Acceptance criteria

- [x] The guide contains exactly three pages in the confirmed order.
- [x] Home/Profile routing and orientation behavior remain unchanged.
- [x] Close never persists an in-progress checkbox change.
- [x] Start/Done persists true and false exactly.
- [x] Existing direct-to-Camera behavior for a stored skip remains intact.
- [x] Focused flow and store tests pass.

## Review focus

State transitions, persistence timing, source-specific completion, orientation,
and accidental changes to Camera behavior.

## Implementation record

- Replaced the four-case page model with `mountItHigh`, `fillTheFrame`, and
  `betterResults`.
- Added a draft `skipNextTime` value that loads from the per-user guide store,
  can only change on the final page, and is reset when the attempt closes.
- Final completion writes the exact draft Boolean before preserving the
  existing Home-to-Camera or Profile-to-Profile route.
- Close exits through the existing fade/orientation path without writing the
  draft.
- Updated existing UI switch cases and test fixtures only as required to
  compile against the three-page model; visual layout remains Phase 2/3 work.

## Verification

Passed on the `Mavio Option C TDD` iOS 26.5 simulator:

```text
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -parallel-testing-enabled NO \
  -only-testing:MavioTests/RecordingFlowTests \
  -only-testing:MavioTests/RecordingGuideStoreTests \
  CODE_SIGNING_ALLOWED=NO

Executed 42 tests, with 0 failures.
```
