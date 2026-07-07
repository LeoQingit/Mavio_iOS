Status: ready-for-agent

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Replace placeholder-only session invalidation behavior with a testable app-owned signal on both platforms. The network layer must signal session invalidation after terminal refresh failure clears auth state, without directly navigating UI.

## Acceptance criteria

- [ ] iOS can inject a session invalidation handler and observes exactly one signal when terminal refresh failure clears the current session.
- [ ] Android can inject the same semantic handler and observes exactly one signal for the same condition.
- [ ] Closing the coordinator prevents stale invalidation signals.
- [ ] Overlapping terminal failures coalesce rather than emit duplicate invalidation events for the same clear.

## Blocked by

None - can start immediately.
