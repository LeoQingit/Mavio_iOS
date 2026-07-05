# Final Review Phase 5: Android App Auth Session Semantics

Status: complete
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Give the Android app layer a narrow way to commit the initial login/register token into shared auth state and prevent clients from over-closing injected auth sessions they do not own.

## Acceptance criteria

- [x] App auth session can explicitly commit an initial `JwtDetail` so the next protected request uses it.
- [x] Injected custom auth sessions are borrowed by default and are not closed when one client closes.
- [x] Owned production session lifecycle still closes the resources created by the client factory.
- [x] Tests cover token seed and borrowed-auth close behavior.

## Completion notes

- Android commit `524ed9b` adds `AppAuthSessionCoordinator.commitAuthSession(...)` and `MavioAPIClient.commitAuthSession(...)`.
- Custom injected auth sessions now remain borrowed; the app-owned adapter releases only the session-owner lease.
- `:mavio-app-networking:test` focused tests and `:mavio-app-networking:check` passed.

## Blocked by

None.
