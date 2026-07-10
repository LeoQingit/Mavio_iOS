# Fence Retries And Transport Attempts By Session Epoch

Status: ready-for-agent
Type: AFK

## Parent

- Spec: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`
- Plan: `docs/superpowers/plans/2026-07-10-network-session-epoch-fencing.md` Task 2

## What to build

Carry the admitted lease through the full request pipeline and fence snapshot work, request preparation, retry sleep, transport attempts, replay recursion, decoding, progress completion, and final delivery. Cancellation is best effort, while the fence prevents a non-cooperative old operation from sending or returning after the account changes.

## Acceptance criteria

- [ ] A 503 or transport failure followed by account switch never starts a new-epoch retry.
- [ ] Retirement cancels retry sleep, real platform transport work, and an external upload.
- [ ] A non-cooperative old success is discarded and the caller receives native cancellation.
- [ ] Epoch cancellation is logged as cancellation and is not wrapped as request failure or unauthorized.
- [ ] Android fatal VM errors preserve their existing escape semantics.

## Blocked by

- `2026-07-10-session-epoch-lease-admission.md`
