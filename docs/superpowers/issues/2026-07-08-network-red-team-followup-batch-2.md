Status: ready-for-agent

# Network Red-Team Follow-Up Batch 2 Issues

## 1. Android CI Trust Hardening

Type: AFK

Blocked by: None

Acceptance criteria:
- [ ] Final Gradle gate cannot inherit `BASH_ENV`, `ENV`, `GITHUB_ENV`, `GITHUB_PATH`, or injected Gradle args from earlier repo scripts.
- [ ] Validator tests cover persistent shell env mutation and env-expansion injection.
- [ ] Network CI config tests require canonical iOS checkout env binding.

## 2. iOS Refresh-Client Generation Safety

Type: AFK

Blocked by: None

Acceptance criteria:
- [ ] Refresh-client terminal failure reports through the current refresh flight gate.
- [ ] Stale refresh-client failure cannot clear a newer logged-in token.
- [ ] Targeted app XCTest covers the production path.

## 3. Android Auth Parity and Cleanup Semantics

Type: AFK

Blocked by: None

Acceptance criteria:
- [ ] Android invalidation emission is generation-bound like iOS.
- [ ] Cleanup cancellation stays cancellation.
- [ ] JVM fatal errors are not suppressed into `Unauthorized`.
- [ ] Wrapped fatal causes are covered.

## 4. iOS Commit Authorization Cancellation Window

Type: AFK

Blocked by: None

Acceptance criteria:
- [ ] Close/cancel can win while authorization callback is still pending.
- [ ] Commit does not run after close during authorization.
- [ ] Authorized state is unwound exactly once.

## 5. Fixture, Coverage, Workflow, and Pin Polish

Type: AFK

Blocked by: Issues 1-4 preferred first

Acceptance criteria:
- [ ] Proactive fixture tests cover real wrapped failure shape.
- [ ] Package coverage excludes tests.
- [ ] Critical coverage includes login state production files.
- [ ] iOS real-backend validator runs before mutable repo steps.
- [ ] Android iOS pin matches paired iOS revision before final CI.
