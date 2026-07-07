Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Align iOS and Android token refresh lifecycle semantics so close before commit cancels or discards refresh work, while close after commit has begun allows that specific commit to finish.

## Acceptance criteria

- [ ] iOS has a deterministic test for close after low-level commit begin but before app commit entry.
- [ ] Android has the same deterministic test and observable behavior.
- [ ] Commit-started refresh can pass the close gate only for the authorized commit path.
- [ ] Close-before-commit remains cancelable and still discards staged sessions.

## Blocked by

None - can start immediately.
