# iOS Toast, Guide Transition, and Camera Edge Layout Design

**Date:** 2026-07-17

**Worktree:** `codex/ui-design-tokens`

## Scope

This batch corrects three existing iOS presentation problems:

1. Global Toasts do not match the approved Lanhu appearance or bottom position.
2. Landscape recording-guide navigation currently moves the complete page instead
   of keeping controls fixed and crossfading only page content.
3. Guide navigation and Camera record controls do not apply the approved physical
   screen versus camera-safe-edge spacing in both locked landscape directions.

This batch does not change recording, analysis, Session scheduling, network,
permission, or Toast queue semantics.

## Design Sources

- Failure Toast and failed task-card placement:
  `0d285f6a-e530-48b4-aa96-55b6d49ff853`
- Default bottom Toast placement and success appearance:
  `5ebbf2e1-9356-4b77-89b3-1caffdfec943`
- User-provided success icon:
  `/Users/leoqin/Downloads/Frame_slices-8/`

## Shared Toast Presentation

### Component Boundary

Introduce one reusable SwiftUI Toast view with typed visual semantics:

- warning;
- success.

The component owns appearance only. Existing presenters retain responsibility for
copy, visibility duration, event dropping, cooldown, keyboard suppression, and
page lifecycle.

Home recording failures use the warning style:

- `Not Enough Storage`;
- `Camera Unavailable`;
- `Microphone Unavailable`;
- `Recording Failed`.

Success feedback uses the success style and the supplied check asset.

### Exact Geometry and Typography

- height: `36pt`;
- width: `12pt + 16pt + 4pt + intrinsic single-line copy width + 12pt`;
- horizontal alignment: centered on the physical screen;
- corner radius: `6pt`;
- icon visual frame: `16 x 16pt`;
- leading card edge to icon: `12pt`;
- icon-to-copy gap: `4pt`;
- copy trailing edge to card edge: `12pt`;
- copy: Inter Regular `12pt`;
- fixed line height: `16pt`;
- copy color: `rgba(255, 255, 255, 1)`;
- copy remains one line.

Every currently defined Home failure and success copy fits on supported iPhone
screens with this formula. This batch does not add font scaling, truncation, or an
unconfirmed maximum-width rule.

Warning uses the existing yellow warning icon. Success imports the supplied
`Frame_slices-8` files at their native `1x`, `2x`, and `3x` scales and gives the
asset a Toast-specific semantic name.

### Exact Card Styling

- border width: `1pt`;
- border: `rgba(255, 255, 255, 0.05)`;
- fill: `rgba(33, 33, 38, 1)`;
- shadow: `rgba(0, 0, 0, 0.16)`;
- shadow offset: `(0, 8pt)`;
- shadow blur radius: `16pt`.

The border is rendered inside the fixed `36pt` card bounds. The shadow must not
alter layout geometry.

### Positioning

The default Toast position is independent of safe areas:

- Toast bottom edge is always `34pt` above the physical screen bottom edge.

The only approved position override is the failed task-card state represented by
Lanhu `0d285...`:

- the task card retains its own approved bottom anchor;
- the failure Toast sits exactly `8pt` above the task card;
- only the position changes; Toast size, styling, typography, and motion remain
  identical to the shared component.

### Motion and Lifetime

Preserve the previously approved Toast behavior:

- opacity only;
- `.easeInOut(duration: 0.20)`;
- no translation, scale, or spring;
- visible for `2s` after fade-in completes;
- noninteractive.

## Recording Guide Transition

### View Structure

Split the current full-page guide rendering into two layers:

1. `RecordingGuideChrome`: Close, Back, Next/final action, and Skip.
2. `RecordingGuideContent`: title, main illustration/card, labels, and descriptive
   copy.

The Chrome layer is positioned once against the physical landscape viewport. It
does not move when the guide page changes. The Content layer renders outgoing and
incoming page content for a crossfade.

### Content Motion

- duration: `0.25s`;
- easing: `easeInOut`;
- outgoing content opacity: `1 -> 0`;
- incoming content opacity: `0 -> 1`;
- no horizontal or vertical movement;
- no scale or spring;
- all guide controls are disabled for the complete transition duration.

The existing transition object remains the source of transition identity,
direction, completion, and interaction locking. Direction no longer changes the
visual offset; it remains relevant for forward/back state transitions and tests.

### Chrome State Changes

- Close remains visible and stationary on every guide page.
- Next remains stationary across Tripod, Height, and Zoom.
- Skip remains visible and stationary across Tripod, Height, and Zoom.
- `Tripod -> Height`: Back fades from opacity `0 -> 1` in the same `0.25s`
  `easeInOut` interval as Content.
- `Height -> Tripod`: Back fades from opacity `1 -> 0` symmetrically.
- Height and Zoom transitions keep Back fully visible and stationary.
- Entering Reminders crossfades only those Chrome elements whose page semantics
  change: Skip hides and the Next action is replaced by the approved final Camera
  action. Close and Back remain stationary.
- Leaving Reminders reverses those state changes.
- Reminders to Camera retains the existing guide-to-camera route transition; the
  guide Content crossfade is not reused for Camera initialization.

## Landscape Edge Policy

The locked `RecordingLandscapeOrientation` determines which physical side contains
the camera cutout. The layout must not infer symmetry from equal safe-area values.

### Camera-Aware Controls

The following controls share one edge policy:

- guide Back;
- guide Next/final Camera action;
- Camera white idle record control;
- Camera red active stop control.

For a control on the camera side:

- distance from the corresponding safe-area edge to the control visual edge is
  `16pt`.

For a control on the non-camera side:

- distance from the physical screen edge to the control visual edge is `32pt`;
- the opposite side's safe-area inset must not be applied.

The white and red record visuals share the same fixed outer `68 x 68pt` control
frame, so switching recording state never changes edge spacing.

### Independent Controls

- Guide and Camera Close visual left edge is always `24pt` from the physical screen
  left edge. It does not adopt the camera-aware `16/32pt` policy.
- Skip visual right edge is always `32pt` from the physical screen right edge. Its
  `44 x 44pt` hit area may extend inward but must not change the visual edge.

## Testing

Implementation proceeds test-first.

### Toast Tests

- exact height, radius, insets, icon size, gap, typography, border, fill, and shadow;
- intrinsic widths for every current Home error copy;
- default bottom edge equals `screenHeight - 34pt` regardless of safe-area inset;
- failed task-card override keeps an exact `8pt` Toast/card gap;
- warning and success icon selection;
- opacity-only `0.20s` motion and existing `2s` lifetime remain unchanged.

### Guide Tests

- outgoing and incoming Content opacity at progress `0`, `0.5`, and `1`;
- no Content or Chrome horizontal offset at any progress;
- fixed Close, Skip, Back, and Next frames during transitions;
- Back fade for Tripod/Height in both directions;
- Skip and final-action state changes for Zoom/Reminders;
- controls stay disabled until transition completion.

### Landscape Tests

For both `landscapeLeft` and `landscapeRight`:

- camera-side Back/Next/record visual edge uses safe-area edge plus `16pt`;
- non-camera-side Back/Next/record visual edge uses physical edge plus `32pt`;
- Close remains at physical left `24pt`;
- Skip visual edge remains at physical right `32pt`;
- Camera idle and active record states produce the same frame.

Run the focused Toast, guide layout, recording flow, Camera layout, and Camera view
tests, followed by the existing combined recording regression suite. Preserve all
unrelated dirty-worktree changes.
