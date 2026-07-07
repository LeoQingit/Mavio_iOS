Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Align iOS and Android token refresh lifecycle semantics so close before commit authorization cancels or discards refresh work, while close after commit authorization has been registered allows that specific commit to finish.

## Acceptance criteria

- [ ] iOS has a deterministic test for close after commit authorization registration but before app commit entry.
- [ ] Android has the same deterministic test and observable behavior.
- [ ] Authorized commit-started refresh can pass the close gate only for the authorized commit path.
- [ ] Close before commit authorization remains cancelable and still discards staged sessions.

## Blocked by

None - can start immediately.
