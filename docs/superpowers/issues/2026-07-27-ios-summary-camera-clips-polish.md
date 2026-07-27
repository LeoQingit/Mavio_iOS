# Polish Summary copy, recording orientation, and Clips cancellation layout on iOS

Status: in-progress
Labels: ready-for-agent, ios, ui
Priority: P1
Depends on: None

## Goal

Correct three user-facing issues without disturbing unrelated worktree changes:

1. In the Session Summary `Total shots`, `Clips found`, and `Longest clip` cards,
   remove the leading number and its following space from the bottom caption.
2. Let camera preview and recording use the device's normal display orientation
   instead of forcing landscape.
3. Keep the Clips `Cancel` action readable on small-screen phones without horizontal
   compression or ellipsis.

## Phases

1. P1 — establish red-capable checks and identify the shared root causes.
2. P2 — implement the smallest iOS fixes and focused regression coverage.
3. P3 — run focused tests/build checks and independently review the resulting diff.

## Acceptance criteria

- The three Summary captions contain only the trailing explanatory copy.
- Camera preview and captured output follow supported device orientation changes and
  no recording screen forces landscape.
- `Cancel` remains fully visible at supported compact phone widths.
- Focused regression checks pass and unrelated local changes remain intact.
