Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Prevent Android `ReplaySafe` upload-file retry from silently replaying changed file content, and clarify or harden `NetworkClient.closeAndDrain()` transport semantics without changing iOS auth close/drain behavior.

## Acceptance criteria

- [x] A failing Android test proves a mutable upload file is not silently replayed with changed contents across attempts.
- [x] Android upload-file retry either rejects changed file metadata deterministically or records a stable-file precondition with executable coverage.
- [x] `closeAndDrain()` transport semantics are covered by source/behavior tests: either it waits for deterministic transport quiescence or docs/tests explicitly state that drain is auth-session scoped while transport close is cancellation-only.
- [x] Focused Android tests pass.
- [x] Strict Android Gradle test run passes for `:mavio-network:check`.

## Completion notes

- Android upload-file replay now captures a stable fingerprint including content hash for replay-safe upload attempts and rejects changed content before replay.
- `NetworkClient.closeAndDrain()` documentation and tests now state the drain contract is auth-session scoped; owned transport close remains cancellation/rejection rather than callback-level quiescence.
- Verified with focused replay/close tests and strict `:mavio-network:check`.

## Blocked by

None - can start immediately.
