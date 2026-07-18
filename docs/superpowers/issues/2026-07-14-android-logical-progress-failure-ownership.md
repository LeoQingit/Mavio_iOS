# Preserve Android logical-send progress failure ownership

Status: complete
Type: AFK
Priority: P2

## Parent

- Spec: `docs/superpowers/specs/2026-07-14-android-progress-ownership-and-required-gate-design.md`
- Plan: `docs/superpowers/plans/2026-07-14-android-progress-ownership-and-required-gate.md`
- Evidence: `.superpowers/sdd/validation-post-transport-progress-ownership.md`
- Design challenge: `.superpowers/sdd/design-review-logical-progress-ownership.md`

## What to build

Atomically arbitrate first ownership between progress cancellation/fatal errors
and downstream decoder/status/auth failures after transport success. Prevent an
already progress-owned cancellation from starting retry sleep, refresh load,
token commit, or replay, without serializing decode behind progress callbacks.

## Acceptance criteria

- [x] Earlier progress cancellation beats a later blocked decoder failure by identity.
- [x] Earlier progress fatal beats a later blocked decoder failure and is not also reported uncaught.
- [x] Earlier decoder failure remains primary; a later distinct progress fatal is reported uncaught exactly once.
- [x] Progress cancellation after upload 401 but before refresh causes zero refresh load/commit, retains the old token, and sends no replay.
- [x] Mailbox locking invokes no external callback/handler/throw while locked.
- [x] Focused and full Android gates pass, followed by independent review.

## Blocked by

None.

## Resolution

A one-lock logical-send arbiter now preserves the first non-cancellation progress failure across retry, cleanup, refresh, and decoder races; mailbox waiters are detached under lock and resumed outside it (`af97bce..db9f6b9..dea1ecf..80189c1`, follow-up `949d57d..d2abf59`).

## Verification

Deterministic RED/GREEN ownership tests, monitor-release regression, `NetworkPipelineTest` `245/245`, and the full Android network gate passed. Runtime re-review v4 was approved with no findings.
