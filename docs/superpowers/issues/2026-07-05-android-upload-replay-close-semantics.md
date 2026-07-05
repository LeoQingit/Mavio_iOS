Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Prevent Android `ReplaySafe` upload-file retry from silently replaying changed file content, and clarify or harden `NetworkClient.closeAndDrain()` transport semantics without changing iOS auth close/drain behavior.

## Acceptance criteria

- [ ] A failing Android test proves a mutable upload file is not silently replayed with changed contents across attempts.
- [ ] Android upload-file retry either rejects changed file metadata deterministically or records a stable-file precondition with executable coverage.
- [ ] `closeAndDrain()` transport semantics are covered by source/behavior tests: either it waits for deterministic transport quiescence or docs/tests explicitly state that drain is auth-session scoped while transport close is cancellation-only.
- [ ] Focused Android tests pass.
- [ ] Strict Android Gradle test run passes for `:mavio-network:check`.

## Blocked by

None - can start immediately.
