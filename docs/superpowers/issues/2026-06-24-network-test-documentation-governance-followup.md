# Network Test and Documentation Governance Follow-Up

Status: needs-triage

## What to build

Clean up non-production-risk governance gaps found during the network review: fragile source-shape tests, missing deterministic streaming-stop assertions, compile-probe timeout handling, and stale network plan/spec state.

## Acceptance criteria

- [ ] Convert fragile source-shape tests to behavior tests where feasible.
- [ ] Make streaming response stop tests deterministic instead of accepting full delivery on timeout.
- [ ] Add timeout and process cleanup to compile-probe tests.
- [ ] Reconcile stale network plan/spec documents with implemented behavior.
- [ ] Clarify that upload optimized presets do not create true background URLSession behavior.

## Blocked by

Requires triage to decide which governance cleanup belongs in one issue versus several smaller issues.
