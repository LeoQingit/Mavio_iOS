# Rotate Refresh Scope During App Session Transitions

Status: ready-for-agent
Type: AFK

## Parent

- Spec: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`
- Plan: `docs/superpowers/plans/2026-07-10-network-session-epoch-fencing.md` Task 4

## What to build

Make login/account-switch and terminal invalidation perform an atomic app transition: retire the epoch, clear the local session, replace the per-epoch refresh scope, then reopen admission. Refresh load, commit, discard, and cleanup must reject stale epoch/generation pairs without permanently closing the long-lived app coordinator.

## Acceptance criteria

- [ ] Starting login/account switch clears the previous account immediately; failure does not restore it.
- [ ] Every open epoch owns a fresh refresh scope and the retired scope closes without closing the app composition.
- [ ] Stale refresh commit, discard, failure cleanup, login response, and terminal invalidation cannot mutate the current session.
- [ ] Ordinary same-epoch refresh does not advance epoch.
- [ ] Public begin/commit auth-session method signatures remain unchanged.

## Blocked by

- `2026-07-10-session-epoch-auth-context.md`
