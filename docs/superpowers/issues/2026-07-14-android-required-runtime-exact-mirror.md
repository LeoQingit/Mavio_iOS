# Make Android required runtime tests an exact mirror

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-android-progress-ownership-and-required-gate-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-android-progress-ownership-and-required-gate.md`
- Evidence: `.superpowers/sdd/validation-android-required-governance.md`

## What to build

Replace the partial required-test smoke list with an exact independent mirror of
the complete `requiredNetworkTests` identity map. Promote the three confirmed
broad-only runtime invariants and the strongest new progress-ownership tests
into the mandatory gate.

## Acceptance criteria

- [x] Missing, extra, renamed, duplicate, or class-substituted required test identities fail the smoke guard.
- [x] Both coordinated-auth close/load tests are mandatory.
- [x] Non-replayable POST mid-body disconnect is mandatory.
- [x] Strong progress ownership and 401 no-refresh regressions are mandatory.
- [x] Mutation probes prove each promoted invariant can turn the required gate red.
- [x] Required and full Android gates pass, followed by independent review.

## Blocked by

Resolved dependency: `docs/superpowers/issues/2026-07-14-android-logical-progress-failure-ownership.md`.

## Resolution

The Android required-runtime gate is now an exact, duplicate-free class-and-display-name mirror, including all promoted runtime sentinels and the two final progress regressions (`80189c1..2c9b34e`, follow-up `5c971d5..20a3257..198bec1`).

## Verification

Five original mutation probes and the detached two-identity RED probe failed as intended; the final required gate passed `69/69`. Governance review v3 was approved with no Critical, Important, or Minor findings.
