# Network Review P1 Remediation Design

## Goal

Fix the runtime and governance issues confirmed by the multi-agent review without reopening deferred URL/host/path/baseURL input-defense work.

## Scope

This batch covers:
- iOS refresh close semantics after a refresh flight has begun commit.
- Android app auth close semantics after the coordinator is closed.
- CI/governance gaps where local fixture/test changes are not yet guaranteed to be present in CI checkout.
- Debug/real-backend credential transport defaults.
- Follow-up test fidelity gaps for auth failure gates and Android upload progress parity.

This batch does not change the accepted single total retry budget design for `429/503 -> 401`; that remains a documented tradeoff unless explicitly redesigned.

## Design

### iOS Refresh Close

`TokenRefreshCoordinator.close(scope:)` must not cancel a shared refresh task once the flight has begun commit. A commit-started flight should be allowed to finish and publish one terminal result to its waiters. Closing before commit may still cancel the flight.

`CoordinatedAuthSession.close()` should become deterministic enough that close-after-use cannot silently start or serve new auth work. The minimal runtime fix is to add closed-state checks around access-token entry points and protect commit-started refresh from cancellation.

### Android App Auth Close

`AppAuthSessionCoordinator` already records `closed`; every token access entry point must honor that state. After close, `ReuseIfValid`, `NoRefresh`, current-token context, and direct current-token helper calls should fail closed instead of returning stale tokens.

### Governance

Fixture/test files must be tracked in the correct git repositories before this work is considered CI-enforceable. Cross-repo pin files should be refreshed only after the relevant local commits exist.

### Security Defaults

Debug and real-backend flows should not carry credentials over cleartext HTTP by default. If the backend cannot serve HTTPS yet, the runner must require explicit opt-in for cleartext real-backend runs and keep production/release defaults HTTPS-only.

### Test Fidelity

Auth failure gate tests should exercise the real pipeline path, not only direct handler calls. Android upload progress fixture tests should feed raw transport progress values into the pipeline so platform parity is tested at the correct layer.

## Verification

Each fix uses a red-green TDD slice:
- Add a failing behavior test.
- Implement the smallest runtime change.
- Run focused tests for the touched side.
- Run existing network package checks before final handoff.

