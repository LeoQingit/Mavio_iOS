Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Harden Android close and auth lifecycle behavior without changing the accepted refresh commit drain semantics. `NetworkClient.close()` should attempt every owned close path even when one resource throws, app auth direct refresh calls should fail after close, and the production refresh client box should release its closed client reference.

## Acceptance criteria

- [ ] `NetworkClient.close()` closes auth session even when owned transport close throws.
- [ ] Multiple close failures preserve the primary failure and attach suppressed failures.
- [ ] `AppAuthSessionCoordinator.loadRefreshedSession()` fails after close.
- [ ] `AppAuthSessionCoordinator.commitRefreshedSession(...)` fails after close without updating `UserCore`.
- [ ] `MavioAPIClient` clears the retained refresh client reference after closing it.
- [ ] Focused `:mavio-network:test` and `:mavio-app-networking:test` lifecycle tests pass.

## Blocked by

None - can start immediately.
