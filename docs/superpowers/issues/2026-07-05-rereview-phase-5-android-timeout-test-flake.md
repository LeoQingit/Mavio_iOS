# Rereview Phase 5: Android Redirect Timeout Test Flake

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-runtime-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-runtime-hardening.md`

## What to build

Keep the redirect timeout regression signal while removing the narrow real-time `Thread.sleep(80)` flake risk from `OkHttpTransportTest`.

## Acceptance criteria

- [x] The test still proves redirected attempts receive remaining per-call timeout, not a reset timeout.
- [x] The scheduler-sensitive sleep window is removed or made non-flaky.
- [x] Focused `OkHttpTransportTest` passes.
- [x] No URL/host/path/baseURL input-defense behavior changes.

## Notes

- Added a narrow `TestingHooks.nanoTime` hook that defaults to `System.nanoTime`, then routed redirect per-call deadline math through that hook.
- Replaced the scheduler-sensitive `Thread.sleep(80)` test dependency with a deterministic virtual nanosecond clock. The test observes `300ms` for the first attempt, advances virtual time by `80ms`, and expects `220ms` for the redirected attempt.
- Verified RED by temporarily forcing reset-to-full redirect semantics; the focused `OkHttpTransportTest` run failed on the redirect timeout regression test. Restored remaining-budget semantics afterward.
- URL/host/path/baseURL input-defense behavior was not changed.

## Blocked by

None.
