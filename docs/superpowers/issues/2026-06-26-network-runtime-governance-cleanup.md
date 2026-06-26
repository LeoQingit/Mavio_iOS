Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Clean up local project governance records after the runtime parity work. Previously completed runtime-hardening issues should no longer advertise themselves as ready work, and the historical raw-URLSession-removal plan file should be tracked.

## Acceptance criteria

- [x] The five completed runtime-hardening issue files are marked `Status: complete`.
- [x] Their acceptance criteria are checked.
- [x] Each completed issue includes completion notes.
- [x] `docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md` is tracked.
- [x] Android and iOS parent repositories have current submodule pointers after runtime tasks.

## Completion notes

Implemented and reviewed during the network runtime parity follow-up. Historical plan tracking, stale Android docs cleanup, and parent submodule pointers are recorded in git history.

## Blocked by

- `docs/superpowers/issues/2026-06-26-android-refresh-discard-removal.md`
- `docs/superpowers/issues/2026-06-26-android-diagnostic-byte-count-parity.md`
- `docs/superpowers/issues/2026-06-26-android-backend-log-category-parity.md`
- `docs/superpowers/issues/2026-06-26-ios-missing-upload-file-progress-parity.md`
