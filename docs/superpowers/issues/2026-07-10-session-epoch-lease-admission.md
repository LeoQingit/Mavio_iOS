# Admit Requests Through Session Epoch Leases

Status: ready-for-agent
Type: AFK

## Parent

- Spec: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`
- Plan: `docs/superpowers/plans/2026-07-10-network-session-epoch-fencing.md` Task 1

## What to build

Give both production network compositions a single session-epoch controller and make normal core sends acquire a native-cancellable lease before work begins. Retirement must close admission, cancel old work without waiting for drain, remember cancellation that races with Task/Job registration, reject requests during transition, and release every lease exactly once. Existing custom auth integrations continue unchanged.

## Acceptance criteria

- [ ] iOS and Android requests capture one stable epoch and inherit it through nested refresh work.
- [ ] Beginning a transition retires existing leases and makes new admission fail with native cancellation.
- [ ] Late cancellation registration, stale transition open, and repeated finish are deterministic and leak no Task/Job/callback reference.
- [ ] Normal success, failure, caller cancellation, and epoch cancellation leave the lease registry empty.
- [ ] No public app API or existing public auth protocol requirement changes.

## Blocked by

None - can start immediately.
