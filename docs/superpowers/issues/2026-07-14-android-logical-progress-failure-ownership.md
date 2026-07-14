# Preserve Android logical-send progress failure ownership

Status: ready-for-agent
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

- [ ] Earlier progress cancellation beats a later blocked decoder failure by identity.
- [ ] Earlier progress fatal beats a later blocked decoder failure and is not also reported uncaught.
- [ ] Earlier decoder failure remains primary; a later distinct progress fatal is reported uncaught exactly once.
- [ ] Progress cancellation after upload 401 but before refresh causes zero refresh load/commit, retains the old token, and sends no replay.
- [ ] Mailbox locking invokes no external callback/handler/throw while locked.
- [ ] Focused and full Android gates pass, followed by independent review.

## Blocked by

None - Option A was explicitly approved.
