Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Move replay-safe Android upload file snapshot work onto an I/O dispatcher so large file copies and hashes do not block the caller coroutine thread.

## Acceptance criteria

- [x] A focused test proves snapshot capture uses an injected dispatcher.
- [x] Production default uses `Dispatchers.IO`.
- [x] Upload file replay snapshot semantics remain unchanged.

## Blocked by

- `2026-07-06-network-review-phase-5-android-upload-progress-monotonic.md`

## Completion notes

- Android network module: `5f93498 fix: dispatch upload replay snapshot IO`
- Android network follow-up: `9542ea0 fix: close upload snapshot cancellation gaps`
- Android root pointer: `8720ca9 chore: update network module for IO dispatch fixes`
- Added focused dispatcher-injection coverage and kept existing upload replay snapshot tests green.
- Added follow-up coverage for cancellation-after-snapshot cleanup and replay `UploadFile` transport execution dispatcher.
