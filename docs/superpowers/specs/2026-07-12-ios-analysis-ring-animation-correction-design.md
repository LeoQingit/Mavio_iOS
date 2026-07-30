# iOS Analysis Ring Animation Correction Design

## Goal

Correct the Upload analysis page ring behavior without changing its layout, dimensions, colors, or analysis state flow.

## Large Progress Ring

- Keep the existing responsive centerline geometry, 12pt stroke, clockwise six-o'clock origin, and gradient.
- Show the 10pt white endpoint dot only while normalized progress is greater than `0` and less than `1`.
- Hide the white endpoint dot when progress reaches `100%`.

## Stage-List Mini Ring

- Keep the existing 18pt frame, 2pt stroke, gradient, six-o'clock origin, and total 1.4-second cycle.
- Divide every cycle into two equal 0.7-second phases.
- Fill phase: progress from `0` to `1` uses `trim(from: 0, to: progress)`, so the leading edge advances clockwise from six o'clock until the ring closes.
- Erase phase: progress from `0` to `1` uses `trim(from: progress, to: 1)`, so the trailing edge advances clockwise from six o'clock until the ring is empty.
- At the cycle boundary the ring is exactly empty, then the next fill phase starts from six o'clock.
- The animation repeats continuously only while the corresponding analysis stage is active.

## Implementation Boundary

Represent the two-phase trim calculation as a small deterministic helper returning `from` and `to` values. `TimelineView(.animation)` remains the animation driver; no new animation state, timer, Canvas renderer, or dependency is introduced.

## Verification

- Add fail-first tests for large-ring dot visibility below and at 100%.
- Add fail-first tests for mini-ring trim bounds at cycle phases `0`, `0.25`, `0.5`, `0.75`, and the wrap boundary.
- Run the focused tests, the existing `MavioUITests`, and a simulator visual check.
- Install and launch the verified Debug build on the connected iPhone with the temporary Debug user.

## Non-Goals

- No changes to analysis progress production, stage selection, navigation timing, dimensions, typography, or assets.
- No Android changes in this correction.
