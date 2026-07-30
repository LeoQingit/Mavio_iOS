# iOS Shared Toast and Clips Feedback Reconciliation Design

**Date:** 2026-07-17

**Worktree:** `codex/ui-design-tokens`

## Purpose and Authority

This document reconciles the completed shared Toast implementation with the
pending Clips task-feedback work. It prevents the Clips implementation from
creating a second Toast renderer or from reintroducing superseded placement
rules.

For Toast-related requirements, this document supersedes conflicting clauses in:

- `docs/superpowers/specs/2026-07-14-ios-photo-picker-analysis-scheduling-feedback-design.md`;
- `docs/superpowers/plans/2026-07-14-ios-clips-task-feedback.md`.

It does not supersede their Clips queue, task-card, retry, cancellation,
keyboard, page-lifecycle, or navigation semantics.

## Chosen Architecture

Use one shared Toast renderer with feature-local presenters.

### Shared design layer

The existing `MavioToastView`, `MavioToastOverlay`, `MavioToastStyle`,
`MavioToastLayout`, and `MavioToastMotion` remain the only Toast rendering and
layout implementation.

The shared layer owns:

- card geometry and styling;
- typography and icon geometry;
- warning and success assets;
- opacity-only fade duration;
- physical-screen and task-card-relative anchors;
- noninteractive rendering.

The pending Clips work must not create `ClipsToastView.swift`, duplicate Toast
layout constants, or add a parallel visual-style enum.

### Feature-local presentation state

Recording and Clips keep separate presenters because their event semantics are
different.

- Recording retains its current replacement and cancellation behavior.
- `ClipsTaskFeedbackPresenter` remains a new Clips-owned state machine.
- Clips owns event dropping, cooldown, keyboard suppression, page-leave
  clearing, queue-event mapping, and task-card state.
- Neither presenter owns Toast geometry or duplicates the shared renderer.

`ClipsToastState` carries copy plus `MavioToastStyle`. Clips success outcomes map
to `.success`; Clips failure outcomes map to `.warning`. No third failure visual
style is introduced.

## Placement Rules

Toast placement is resolved in the view layer from the currently rendered task
card geometry. A presenter or model must never persist a `CGRect`.

### No visible task card

- Center the Toast on the physical screen.
- Its bottom edge is exactly `34pt` above the physical screen bottom.
- Safe-area insets do not change this position.

### Visible task card

- This rule applies to both success and warning Toasts.
- Keep the task card at its approved anchor.
- Center the Toast horizontally with the task card.
- The Toast bottom edge is exactly `8pt` above the task-card top edge.
- The shared `MavioToastLayout.taskCardSpacing` is the single source of the
  `8pt` value.
- Clips must not define a second `failureToastCardGap` constant.

The card-relative rule supports both failure feedback and queued-batch handoff,
where a success Toast appears above the retained card for the next batch.

## Motion and Timing

All Toasts use the shared visual motion contract:

- opacity only;
- `0.20s easeInOut` fade-in and fade-out;
- no translation, scale, or spring;
- noninteractive.

Clips retains its feature-specific timing semantics:

- the two-second visible interval starts after fade-in completes;
- arrivals while visible are consumed and discarded;
- arrivals during the `0.2s` post-hide cooldown are consumed and discarded;
- arrivals while the keyboard is visible are consumed and discarded;
- a Toast covered by a player or confirmation continues its timer;
- leaving Clips clears the current Clips Toast, task card, and timers.

These rules belong to `ClipsTaskFeedbackPresenter`; they must not be added to
`MavioToastView` or to the Recording presenter.

## Layering and Route Boundaries

Clips feedback remains local to `ClipsView` with this order:

`Clips content < task card/Toast < full-screen player < confirmation modal`

The parent-level Recording Toast in `MainTabView` cannot participate in this
local `zIndex` ordering. Therefore:

- entering Clips immediately clears any currently presented Recording Toast;
- Clips displays only feedback owned by `ClipsTaskFeedbackPresenter`;
- leaving Clips clears Clips Toast and task-card state;
- a cleared Recording Toast is not restored after leaving Clips;
- opening the full-screen player or delete confirmation is not leaving Clips.

The route transition, not a local `zIndex`, enforces the boundary between the
parent Recording Toast and Clips feedback.

## Required Plan Changes

The pending Clips task-feedback plan must be revised before implementation:

1. Remove `ClipsToastView.swift` from the file map and Task 5.
2. Make `ClipsToastState.style` use `MavioToastStyle`.
3. Render Clips Toasts through `MavioToastOverlay`.
4. Replace the old bottom-safe-area wording with the physical-bottom `34pt`
   rule.
5. Apply `.aboveTaskCard` to every Toast while a task card is visible, not only
   failure Toasts.
6. Remove duplicate Toast size, style, motion, and `8pt` constants from Clips.
7. Keep `ClipsTaskFeedbackPresenter` and its timing/drop tests feature-local.
8. Add an explicit Recording-Toast dismissal when navigation enters Clips.
9. Test parent/local overlay isolation and the complete Clips layer order.

## Test Contract

### Shared renderer tests

- warning and success styles use the approved assets;
- physical-bottom placement ignores safe areas and remains `34pt`;
- card-relative placement keeps an exact `8pt` gap for both styles;
- intrinsic one-line sizing remains unchanged;
- rendering stays noninteractive and opacity-only.

### Clips presenter tests

- success and failure outcomes map to shared styles;
- the timer starts after the shared fade-in duration;
- visible, cooldown, and keyboard windows discard new events;
- route departure clears Clips feedback;
- full-screen and confirmation presentation do not clear or pause feedback.

### Clips integration tests

- no task card uses the physical-bottom anchor;
- any visible task card uses the `8pt` card-relative anchor;
- queued-batch success remains above the retained next-batch card;
- entering Clips removes a parent Recording Toast;
- full-screen player and confirmation modal cover local Clips feedback;
- leaving Clips does not restore the cleared Recording Toast.

## Out of Scope

This reconciliation does not change:

- Clip task queue ordering or execution;
- task-card visual geometry;
- partial-failure and retry semantics;
- stop-current or stop-all behavior;
- Recording Toast event replacement behavior;
- any Android Toast implementation.
