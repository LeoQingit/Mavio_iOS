# Bound Android unobserved refresh fatal retention

Status: complete

## What to build

Prevent repeated non-cooperative refresh failures after waiter cancellation from accumulating an unbounded list of fatal exception graphs.

## Acceptance criteria

- [x] Repeated unobserved fatal refresh failures retain a constant bounded number of errors.
- [x] Close/drain still surfaces the retained fatal according to existing policy.
- [x] Ordinary refresh flights remain available unless the chosen bounded policy explicitly closes the coordinator.

## Blocked by

None - can start immediately.

## Resolution

The coordinator now retains only the first unobserved fatal in a single nullable slot. Later
unobserved fatals are dropped without retaining their exception graphs. Draining atomically takes
and clears that slot while preserving the existing close completion semantics.

## TDD evidence

- RED: against the exact old `HEAD` coordinator source, 100 sequential
  cancelled-waiter/non-cooperative fatal flights failed `expected: 0 but was: 99` suppressed
  exceptions on the first fatal under the old list implementation.
- GREEN: the same 100-flight test retains and drains only the first fatal with no suppressed
  exception graph; a normal refresh still succeeds before close.
- Repeated `closeAndDrain()` observes the same completed close result without duplicating the fatal.
- Focused regression test: PASS (100 flights).
- Complete `TokenRefreshCoordinatorTest`: PASS (63/63).
- Full isolated module `check`: `:test` ran 524 tests, with 522 passing. The two out-of-scope
  failures were `SessionEpochContractFixtureTest.required runtime scenarios match shared session
  epoch contract` and `SourceContractAuditTest.upload data transport path does not call public
  copying getter`; `check` stopped at the failed test task.
- Full module `git diff --check`: PASS.

## Files

- `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- `docs/superpowers/issues/2026-07-12-android-bound-unobserved-refresh-fatals.md`
