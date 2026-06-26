Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Align iOS missing-upload-file progress behavior with Android. A missing upload file should fail with `fileNotFound` before transport starts and should not emit upload progress `0`.

## Acceptance criteria

- [x] Missing upload file failure emits no progress callback.
- [x] Missing upload file still throws `NetworkError.fileNotFound`.
- [x] The URL loading protocol is not started for the missing-file case.
- [x] Pre-cancelled missing upload behavior remains cancellation without progress.
- [x] iOS root records the updated `Packages/MavioNetwork` submodule pointer after the submodule commit.

## Completion notes

Implemented and reviewed during the network runtime parity follow-up. Focused tests passed for this slice.

## Blocked by

None - can start immediately.
