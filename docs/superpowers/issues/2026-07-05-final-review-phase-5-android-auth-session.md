# Final Review Phase 5: Android App Auth Session Semantics

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-final-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-final-review-remediation.md`

## What to build

Give the Android app layer a narrow way to commit the initial login/register token into shared auth state and prevent clients from over-closing injected auth sessions they do not own.

## Acceptance criteria

- [ ] App auth session can explicitly commit an initial `JwtDetail` so the next protected request uses it.
- [ ] Injected custom auth sessions are borrowed by default and are not closed when one client closes.
- [ ] Owned production session lifecycle still closes the resources created by the client factory.
- [ ] Tests cover token seed and borrowed-auth close behavior.

## Blocked by

None.
