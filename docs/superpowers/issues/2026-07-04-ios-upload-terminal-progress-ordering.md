Status: ready-for-review

## What to build

Make iOS queued upload progress terminal ordering deterministic so no intermediate progress callback can be observed after terminal `1.0`.

## Acceptance criteria

- [x] A queued/concurrent callback test proves intermediate progress after terminal is dropped.
- [x] Existing cancellation and handler-release tests still pass.
- [x] No public API changes are introduced.

## Verification

- Worker red check confirmed the new ordering test failed before the relay fix.
- `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests` passed for the package pipeline tests.

## Blocked by

None - can start immediately.
