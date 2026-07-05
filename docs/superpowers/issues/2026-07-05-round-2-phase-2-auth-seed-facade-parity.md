# Round 2 Phase 2: Auth Seed Facade Parity

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-2-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-2.md`

## What to build

Align iOS app-facing auth session seeding with Android's existing `MavioAPIClient.commitAuthSession(...)` behavior. The seed hook belongs in the app facade and updates app auth state; the core network package must remain app-state agnostic.

## Acceptance criteria

- [ ] iOS app facade exposes a token/session seed hook equivalent to Android's app-facing hook.
- [ ] The new iOS hook is covered by a focused app wiring test.
- [ ] Core `Packages/MavioNetwork` does not depend on app auth state.
- [ ] Cross-platform contract docs note the matching app-facing seed semantics.

## Blocked by

None - can start immediately.
