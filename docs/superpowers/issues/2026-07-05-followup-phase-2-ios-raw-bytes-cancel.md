Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Make the iOS raw `URLSession.bytes` fallback cancel its underlying task whenever local response body limits terminate collection before EOF.

## Acceptance criteria

- [x] `NetworkSession.swift` cancels `bytes.task` before each local early throw after `URLSession.bytes(for:)` creates a task.
- [x] A SwiftPM source guard locks the five raw fallback local early exits to explicit `bytes.task.cancel()` calls.
- [x] Focused SwiftPM tests pass for the raw source guard and raw diagnostic capped success path.

## Completion notes

- Tried behavioral raw-session tests for content-length and streaming early exits first. The streaming case closes when the async byte sequence exits even without an explicit cancel, and the content-length case is timing-dependent because `URLSession.bytes(for:)` may not return a response until body bytes arrive. The committed guard is intentionally source-level because the reviewed defect is a future-regression risk in local early-exit branches, while existing runtime behavior is not a stable oracle for explicit cancellation.
- Verified with `swift test --filter NetworkPipelineTests/testRawURLSessionDataResponseCancelsTaskBeforeLocalBodyLimitEarlyExits --filter NetworkPipelineTests/testRawURLSessionDiagnosticCappedDataContinuesScanningAfterRetainedCapUntilBackendSummaryComplete`.

## Blocked by

None - can start immediately.
