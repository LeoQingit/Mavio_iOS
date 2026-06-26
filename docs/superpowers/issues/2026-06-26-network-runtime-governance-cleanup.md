Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Clean up local project governance records after the runtime parity work. Previously completed runtime-hardening issues should no longer advertise themselves as ready work, and the historical raw-URLSession-removal plan file should be tracked.

## Acceptance criteria

- [ ] The five completed runtime-hardening issue files are marked `Status: complete`.
- [ ] Their acceptance criteria are checked.
- [ ] Each completed issue includes completion notes.
- [ ] `docs/superpowers/plans/2026-06-24-network-raw-urlsession-entry-removal.md` is tracked.
- [ ] Android and iOS parent repositories have current submodule pointers after runtime tasks.

## Blocked by

- `docs/superpowers/issues/2026-06-26-android-refresh-discard-removal.md`
- `docs/superpowers/issues/2026-06-26-android-diagnostic-byte-count-parity.md`
- `docs/superpowers/issues/2026-06-26-android-backend-log-category-parity.md`
- `docs/superpowers/issues/2026-06-26-ios-missing-upload-file-progress-parity.md`
