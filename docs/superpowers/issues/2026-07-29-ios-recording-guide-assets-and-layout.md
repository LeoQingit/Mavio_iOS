# Add Lanhu assets and the responsive recording-guide layout

Status: complete
Labels: ios, recording, ui
Priority: P1
Phase: 2 — assets and layout
Depends on: `docs/superpowers/issues/2026-07-29-ios-recording-guide-lanhu-contract.md`
Source: Lanhu project `08b10451-dcea-49e4-8a02-60fec2c17ffc`

## Goal

Import the exact Lanhu SVG artwork and encode the confirmed 812×375 @1x layout
as small, testable calculations.

## Fixed coordinate contract

- Use physical screen coordinates and ignore horizontal safe-area avoidance.
- Background is `#0C0C10`.
- Close visual frame is `(24, 62, 20, 20)` with a centered 44×44 hit target.
- Title is centered at top 60 with height 24, Inter Semibold 20, white.
- Indicator is 48×4, trailing 24, top 70. Its vertical center equals Close's.
- Active indicator segment is 20×4 white; inactive is 10×4 `#727285`;
  gaps are 4 and corner radius is 2.
- Card-group center Y is `height / 2 - 2.5`.
- Page 1 uses two nominal 320×148 cards with a 16 gap and scale
  `min(1, (width - 172) / 640)`.
- Pages 2 and 3 use three nominal 208×148 cards with 16 gaps and scale
  `min(1, (width - 188) / 624)`.
- Card radius is 12 and fill is 3% white. Card dimensions, radius, artwork,
  internal content, and hanging badges scale together on narrower screens.
- Correct/error badges are nominally 40×40, centered on each applicable card's
  bottom-edge midpoint.
- Page 3's nominal internal group is 84 high: 48 icon, 20 gap, and 16 label;
  the complete group is centered within its card.

## Bottom contract

- Buttons are 48 high, 32 from the bottom, radius 30.
- Back is 86 wide; gap is 16; the Back/primary group is centered.
- Page 1/2 primary is 86 wide. Page 3 primary is
  `min(260, width - 426)` to preserve a minimum 16 gap to Skip.
- Skip is a fixed 122×20 visual and hit frame, trailing 24, vertically centered
  with buttons. Its checkbox is 20×20, radius 6, with an 8 gap to the label.
- Active fill is `#CBFF3D`; active content is `#1D1D1D`.
- Disabled Back uses `#202026`, a 1pt 5%-white inner border, and `#3D3D40`.
- Secondary text/borders and inactive indicator use `#727285`.
- Close uses `#9E9E9F`.

## Scope

- Import only the SVGs used by the three pages.
- Prefer existing Design tokens and native SwiftUI layout over new frameworks.
- Add deterministic layout unit tests at 812pt, at 667pt, below reference width,
  and above reference width.

## Acceptance criteria

- [x] Shipping artwork is sourced from the approved Lanhu SVG exports.
- [x] Reference-size positions, dimensions, gaps, colors, and radii match the
      fixed contract.
- [x] Cards scale down but never up; chrome, buttons, and Skip do not card-scale.
- [x] Page 3 internal groups remain centered.
- [x] Start/Done shrinks only when required to keep 16pt from Skip.
- [x] Focused layout tests pass.

## Review focus

Coordinate-space mistakes, safe-area leakage, double-scaling, SVG padding,
small-width overlap, and unneeded layout abstractions.

## Implementation record

- Imported 19 approved Lanhu SVG exports as semantic vector imagesets with
  `preserves-vector-representation`; the unchecked box is rendered natively
  as a transparent 20pt rounded rectangle with a 1pt `#727285` stroke.
- Added semantic `MavioUI.Assets` names without replacing the existing Camera
  or legacy guide assets.
- Encoded physical-coordinate chrome, indicator segments, responsive card and
  badge frames, centered result content, bottom buttons, and the exact Skip
  frame in `RecordingGuideLayout`.
- Replaced the legacy four-page screenshot/layout suite with deterministic
  geometry and asset-loading checks at 812, 667, 600, and 900 points.
- Kept the legacy view-facing layout helpers temporarily so the app remains
  buildable before the Phase 3 view replacement; they are not part of the new
  contract.

## Verification

Passed on the `Mavio Option C TDD` iOS 26.5 simulator:

```text
xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -parallel-testing-enabled NO \
  -only-testing:MavioTests/RecordingGuideLayoutTests \
  -only-testing:MavioTests/RecordingProjectConfigurationTests \
  CODE_SIGNING_ALLOWED=NO

Executed 12 tests, with 0 failures.
```

`git diff --check` also passed, and all 19 new imagesets were validated as
single-file SVG vectors with `preserves-vector-representation`.
