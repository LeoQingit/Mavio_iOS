# Android Fatal JVM Errors Escape Network Recovery

Status: ready-for-agent

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, M3.

Spec: `docs/superpowers/specs/2026-06-30-android-fatal-jvm-errors-escape-network-recovery-design.md`

Plan: `docs/superpowers/plans/2026-06-30-android-fatal-jvm-errors-escape-network-recovery.md`

## What to build

Android network recovery paths must not convert fatal JVM `Error` instances into ordinary network failures, decoding failures, or token refresh retry failures. Recoverable `Exception` instances keep the existing behavior.

## Acceptance criteria

- [ ] A fatal `Error` thrown by transport escapes from the pipeline unchanged and is not wrapped in `NetworkError.RequestFailed`.
- [ ] A fatal `Error` thrown by response decoding escapes unchanged and is not wrapped in `NetworkError.DecodingFailed`.
- [ ] A fatal `Error` thrown by token refresh loading escapes unchanged and is not retried.
- [ ] Existing cancellation behavior remains unchanged.
- [ ] Existing recoverable exception wrapping and retry behavior remains unchanged.
- [ ] Focused Android network tests pass.

## Blocked by

None - can start immediately.
