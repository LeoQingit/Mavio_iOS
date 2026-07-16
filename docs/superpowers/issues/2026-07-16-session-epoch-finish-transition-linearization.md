# Linearize session epoch finish against transition

Status: ready-for-agent
Type: AFK
Priority: P1

## Parent

- Spec: `docs/superpowers/specs/2026-07-16-session-epoch-finish-transition-linearization-design.md`
- Plan: `docs/superpowers/plans/2026-07-16-session-epoch-finish-transition-linearization.md`
- Original epoch contract: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`

## Problem

Both app networking implementations detach active request leases under the
session epoch controller lock and retire those leases only after releasing the
lock. A request that has passed its final epoch check can call `finish()` in
that interval, change its lease from active to finished, and make the later
retirement a no-op. The old request can then return a result after account
switch, sign-out, login, or terminal invalidation has already begun.

## What to build

Make lease finish and epoch transition compete at one controller-owned
linearization point on iOS and Android. Preserve best-effort cancellation,
late cancellation registration, idempotent finish, and non-blocking session
transitions. Do not add public API or a result-delivery acknowledgement state
machine.

## Acceptance criteria

- [ ] If lease finish linearizes before transition, finish succeeds and the
      later transition does not retire that completed lease.
- [ ] If transition linearizes before finish, the lease is retired before it
      is detached and the later finish cannot restore or complete it.
- [ ] Cancellation actions and Android Jobs are invoked outside the controller
      lock.
- [ ] iOS and Android use the same observable semantics and lock order.
- [ ] Deterministic tests reproduce the old finish-versus-transition race and
      pass after the fix.
- [ ] Existing late registration, idempotent finish, stale transition, close,
      epoch fixture, and request fencing tests remain green.
- [ ] Focused and complete dual-platform gates pass, followed by independent
      review.

## Exclusions

- Upload progress finalization outside the request epoch lease.
- Callback/decode hard deadlines and JSON replay re-encoding.
- URL, host, path, and base URL validation.
- GitHub configuration and all other previously accepted or deferred topics.

## Blocked by

None - the design decision is approved.
