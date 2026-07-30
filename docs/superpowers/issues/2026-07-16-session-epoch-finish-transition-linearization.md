# Linearize session epoch outcome and finish against transition

Status: complete
Type: AFK
Priority: P1

## Parent

- Spec: `docs/superpowers/specs/2026-07-16-session-epoch-finish-transition-linearization-design.md`
- Plan: `docs/superpowers/plans/2026-07-16-session-epoch-finish-transition-linearization.md`
- Follow-up plan: `docs/superpowers/plans/2026-07-16-session-epoch-outcome-commit-followup.md`
- Original epoch contract: `docs/superpowers/specs/2026-07-10-network-session-epoch-fencing-design.md`

## Problem

The original lease-local finish and activity checks did not share a controller
ordering with session transition. Controller-owned finish fixed final lifetime
drain, but an inherited or detached child can legitimately keep the shared
lifetime open after its parent has an outcome to deliver. Result delivery
therefore also needs an atomic controller-owned commit independent of final
lease cleanup.

## What to build

Use the existing activity-check SPI as the outcome-commit operation and keep
`finish()` as delayed lifetime cleanup. Both operations compete with transition
under the controller lock. Preserve best-effort cancellation, late
registration, idempotent finish, detached-child lifetime, and non-blocking
session transitions without adding public API or a persistent acknowledgement
state machine.

## Acceptance criteria

- [x] If lease finish linearizes before transition, finish succeeds and the
      later transition does not retire that completed lease.
- [x] If transition linearizes before finish, the lease is retired before it
      is detached and the later finish cannot restore or complete it.
- [x] If outcome commit linearizes before transition, the exact success or
      ordinary failure remains deliverable even when transition later precedes
      final lifetime drain.
- [x] If transition linearizes before outcome commit, native cancellation is
      synchronously published and the old outcome is not delivered.
- [x] Cancellation actions and Android Jobs are invoked outside the controller
      lock.
- [x] iOS and Android use the same observable semantics and controller-to-lease
      lock order.
- [x] Deterministic tests reproduce finish, outcome-commit, detached-borrow,
      committed-success, and committed-ordinary-failure races.
- [x] Existing late registration, idempotent finish, stale transition, close,
      epoch fixture, and request fencing tests remain green.
- [x] Focused and complete dual-platform runtime gates pass, followed by clean
      independent reviews. The approved iOS coverage exclusion is recorded
      below.

## Evidence

### Commits

- Initial iOS finish settlement: package unchanged, root `acd3cb3`.
- Initial Android finish settlement: root `a21b41a`.
- Finish-time retirement publication: iOS package `f897708`, root `fa4270b`;
  Android network `e4957f5`, root `f24170e`.
- Controller-owned outcome commit: iOS package `f792c97`, root `5405f02`;
  Android network `427651e`, root `44e09f8`.
- Android committed-outcome cleanup correction: network `a047ce7`, root
  `3df06eb`.

### TDD and review

- Both controller tests first failed because activity checks completed while
  transition held the controller lock, then passed after controller-backed
  checks.
- Both obsolete finish-time rejection tests first failed under the amended
  commit-first contract, then passed after removing post-settlement rejection.
- Android wrapper regressions proved committed success and ordinary failure
  were initially replaced by cleanup cancellation; both passed after recording
  the committed outcome across cleanup.
- iOS independent review: Critical 0, Important 0, Minor 0.
- Android initial review found three cleanup findings; the fix-wave re-review:
  Critical 0, Important 0, Minor 0.

### Final verification

- `MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-unit-tests.sh`: package,
  backend smoke, and 188 app wiring tests passed.
- Android network/app full test, required-test, JaCoCo, and `check` tasks:
  `BUILD SUCCESSFUL`.
- Required Android identities: network 86, app 76; no required skips.
- Shared session-epoch fixture: iOS 1/1 and Android `BUILD SUCCESSFUL`.
- iOS package coverage passed; app tests passed 188/188 and overall app
  coverage was 93.18% (2555/2742).
- The coverage script exited 1 only for the explicitly accepted unchanged
  `AppNetworkEnvironmentProvider.swift` result, 76.00% (19/25) versus 80%.

## Exclusions

- Upload progress finalization outside the request epoch lease.
- Callback/decode hard deadlines and JSON replay re-encoding.
- URL, host, path, and base URL validation.
- GitHub configuration and all other previously accepted or deferred topics.
- `AppNetworkEnvironmentProvider.swift` per-file coverage remediation.

## Blocked by

None.
