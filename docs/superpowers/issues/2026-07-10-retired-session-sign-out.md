# Sign Out With One-Shot Retired Session Authorization

Status: ready-for-agent
Type: AFK

## Parent

- Spec: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`
- Plan: `docs/superpowers/plans/2026-07-10-network-session-epoch-fencing.md` Task 5

## What to build

Make sign-out security-first by retiring local state before transport, then sending one fixed server sign-out attempt with an opaque, once-consumable authorization captured from the retired session. This special path bypasses normal epoch admission but cannot refresh, retry, replay 401, or inject a token into arbitrary requests.

## Acceptance criteria

- [ ] Sign-out racing with refresh leaves no local session and refresh cannot restore it.
- [ ] Sign-out racing with B login sends only A's retired token and never clears B.
- [ ] Retired authorization is thread-safe, consumes once, and is accepted only by the fixed sign-out path.
- [ ] A 2xx or 401 completes; network/5xx is returned without local rollback.
- [ ] Missing retired token skips the server call and completes local logout.

## Blocked by

- `2026-07-10-session-epoch-refresh-scope-transitions.md`
