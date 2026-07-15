# Fail fast on same-flight refresh callback reentry

Status: complete
Type: AFK
Priority: P1

## Parent

- Audit: `.superpowers/sdd/2026-07-15-final-runtime-audit-cross-validation.md`
- Plan: `docs/superpowers/plans/2026-07-15-refresh-callback-same-scope-reentry.md`

## Problem

On both platforms, a public auth callback executing refresh flight F can call
the same coordinator for the same scope. The nested call registers as another
waiter on F and waits for F, while F cannot complete until the callback returns.
The confirmed production scenario is `commitRefreshedSession` calling
force-refresh; load and discard callbacks have the same dependency-cycle shape.

There is no timeout or cancellation edge that can safely resolve this cycle.

## Decision

Attach a private current-flight execution context to all refresh callbacks. At
refresh entry, fail fast only when the context identifies the same coordinator,
same scope, and same still-active flight. Return the existing platform
`NetworkError.invalidRequest` / `NetworkError.InvalidRequest` with the exact
reason `Token refresh callback cannot re-enter its active refresh scope.`

Different scopes and coordinators remain legal. An unstructured child that
inherits stale context but runs after the original flight completes is also
legal because the active-flight identity no longer matches.

## Acceptance criteria

- [x] Deterministic pre-fix tests prove same-scope commit callback reentry does
  not complete within a bounded interval on both platforms.
- [x] Same-scope reentry fails promptly with the exact InvalidRequest reason;
  when the callback catches it, the outer commit can still succeed exactly once.
- [x] Uncaught reentry failure terminates the outer flight as a commit-stage
  failure, clears it, and permits a later refresh.
- [x] Different-scope and different-coordinator callback refreshes remain legal.
- [x] A stale inherited context running after its originating flight completes
  does not false-positive.
- [x] Existing cancellation, close/drain, commit authorization, and single-flight
  tests remain GREEN; independent reviews find no unresolved issue.

## Exclusions

- No recursive same-scope refresh support or heavier auth state machine.
- No public API or new public error type.
- Detached work that deliberately strips execution context is not assigned
  causal ownership; existing close/session-epoch guards remain authoritative.
- No change to accepted refresh fallback, terminal invalidation, or retry count.

## Evidence

- Both pre-fix commit probes remained pending for the bounded interval and then
  drained through explicit escape gates; no task or flight was stranded.
- iOS uses a private UUID/scope/flight-ID `TaskLocal` around load, commit, and
  discard. Android reuses `CurrentFlightContext`; its final guard checks
  completed/cancelled state and active reentry atomically under the flight
  mutex.
- A review-driven Android RED reproduced the completed-result/map-cleanup
  window as an incorrect `InvalidRequest`; the final deterministic window test
  is GREEN and registered in the required gate.
- Direct load, commit, and discard tests, different scope/coordinator tests,
  stale-context/newer-flight tests, uncaught commit-stage cleanup, and caller
  cancellation precedence are GREEN on both platforms with the exact shared
  reason.
- iOS: coordinator 42/42, TSan 42/42, full package 655/655 through the package
  required runner, and the exact required identity passed independently.
- Android: coordinator 92/92 and required runtime gate 77/77. Full module
  `check` exposed pre-existing order-sensitive close/discard/fatal tests from
  the separately tracked discard-retention work; every reported test passed
  when rerun alone. No current reentry regression failed.
- Final independent iOS, Android, and cross-platform reviews reported no
  unresolved P0-P3 finding after test-cleanup corrections.
- Commits: iOS package `2652466`; Android module `ef5186c`; Android parent
  `98adb38`; iOS parent/gates `c87b643`.
- Report: `.superpowers/sdd/2026-07-15-refresh-callback-same-scope-reentry-report.md`.
