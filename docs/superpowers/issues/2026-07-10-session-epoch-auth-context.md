# Keep Authentication Context Inside Its Session Epoch

Status: ready-for-agent
Type: AFK

## Parent

- Spec: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`
- Plan: `docs/superpowers/plans/2026-07-10-network-session-epoch-fencing.md` Task 3

## What to build

Bind production failure gates to both session epoch and generation, and treat token, gate, and session identity as one coherent internal snapshot. Proactive refresh, forced 401 refresh, fallback, replay, and failure cleanup must remain in the request's admitted epoch while same-epoch token rotation remains valid.

## Acceptance criteria

- [ ] An A request cannot retry or replay with B's token after B opens.
- [ ] A failed proactive refresh cannot send A's fallback after retirement.
- [ ] A late A 401 or stale A/C gate cannot clear or preserve B incorrectly.
- [ ] Same-epoch refresh advances generation and allows the original request to continue.
- [ ] Android auth-context constructor/copy/destructuring/JVM shape and custom-auth behavior remain compatible.

## Blocked by

- `2026-07-10-session-epoch-retry-attempt-fencing.md`
