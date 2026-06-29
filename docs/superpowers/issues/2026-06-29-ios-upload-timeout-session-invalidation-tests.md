# iOS Upload Timeout Session Invalidation Tests

Status: complete

## Parent

Review: 2026-06-29 Claude fourth-round verification of upload timeout profiles.

## What to build

Add iOS regression tests for non-standard upload timeout profiles so the per-upload URLSession lifecycle is guarded without changing runtime behavior. Long-profile uploads must create a dedicated session and invalidate it with `finishTasksAndInvalidate()` on every exit path.

## Acceptance criteria

- [x] Non-standard upload timeout profiles still route through a dedicated URLSession instead of the shared transport session.
- [x] The dedicated upload session lifecycle is guarded by `defer { sessionOwner.finishTasksAndInvalidate() }`.
- [x] The success path remains covered by existing dedicated-session routing tests.
- [x] HTTP failure and cancellation paths exercise non-standard timeout-profile uploads through a URLSession-backed client.
- [x] No runtime code changes are required.

## Blocked by

- None - can start immediately

## Verification

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadTimeoutProfileDedicatedSession
```

## Completion notes

- Added a source-level lifecycle guard that locks the dedicated upload session block to `makeUploadSession(...)` / `makeCustomSession(...)` plus `defer { sessionOwner.finishTasksAndInvalidate() }`.
- Added URLProtocol-backed HTTP failure and cancellation tests using non-standard upload timeout profiles.
- This does not close C8 / A6 (`NetworkClient` owned-session `close()/invalidate()`), which remains an API ownership follow-up.
