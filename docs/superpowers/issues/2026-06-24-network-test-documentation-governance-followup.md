# Network Test and Documentation Governance Follow-Up

Status: split-into-child-issues

## What to build

Clean up non-production-risk governance gaps found during the network review: fragile source-shape tests, missing deterministic streaming-stop assertions, compile-probe timeout handling, and stale network plan/spec state.

## Acceptance criteria

- [x] Convert fragile source-shape tests to behavior tests where feasible.
- [x] Make streaming response stop tests deterministic instead of accepting full delivery on timeout.
- [x] Add timeout and process cleanup to compile-probe tests.
- [ ] Reconcile stale network plan/spec documents with implemented behavior.
- [ ] Clarify that upload optimized presets do not create true background URLSession behavior.

## Blocked by

Requires triage to decide which governance cleanup belongs in one issue versus several smaller issues.

## Split Result

This parent issue was split into independently executable child issues on 2026-06-29. Do not execute it as a monolithic task.

- `docs/superpowers/issues/2026-06-29-network-source-shape-tests-behavior-conversion.md` - closed.
- `docs/superpowers/issues/2026-06-29-network-streaming-stop-determinism.md` - closed.
- `docs/superpowers/issues/2026-06-29-network-compile-probe-timeout-cleanup.md` - closed.
- `docs/superpowers/issues/2026-06-29-network-stale-docs-state-reconciliation.md` - active.
- `docs/superpowers/issues/2026-06-29-network-upload-optimized-background-session-docs.md` - active.
