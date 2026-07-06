Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Move replay-safe Android upload file snapshot work onto an I/O dispatcher so large file copies and hashes do not block the caller coroutine thread.

## Acceptance criteria

- [ ] A focused test proves snapshot capture uses an injected dispatcher.
- [ ] Production default uses `Dispatchers.IO`.
- [ ] Upload file replay snapshot semantics remain unchanged.

## Blocked by

- `2026-07-06-network-review-phase-5-android-upload-progress-monotonic.md`
