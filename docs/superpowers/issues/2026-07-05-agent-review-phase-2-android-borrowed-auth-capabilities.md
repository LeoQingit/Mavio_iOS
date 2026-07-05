Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-agent-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-agent-review-remediation.md`

## What to build

Preserve optional auth-session capabilities through Android borrowed custom auth ownership so ownership release behavior does not alter auth semantics.

## Acceptance criteria

- [x] A custom auth session implementing optional current-token/access-context capabilities keeps those capabilities after dependency wiring.
- [x] `.NoRefresh` or equivalent explicit-auth behavior does not trigger refresh just because the session was borrowed.
- [x] Existing borrowed ownership close behavior remains unchanged.
- [x] Focused `MavioAPIClientTest` passes.
- [x] Spec/parity and code-quality reviewers approve.

## Completion notes

- Implemented in Android root commit `adb910d`.
- Focused `MavioAPIClientTest` and app-networking changed-area tests passed with dependency verification enabled.

## Blocked by

- `2026-07-05-agent-review-phase-1-android-token-generation.md`
