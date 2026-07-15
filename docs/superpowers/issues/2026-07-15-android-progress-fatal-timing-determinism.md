# Make Android raw-progress fatal timing coverage deterministic

Status: complete
Type: AFK
Priority: P2

## Parent

- Diagnosis: `.superpowers/sdd/2026-07-15-android-progress-fatal-timing-flake-diagnosis.md`
- Plan: `docs/superpowers/plans/2026-07-15-android-progress-fatal-timing-determinism.md`
- Integration plan: `docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md`

## Problem

`OkHttpTransportTest.transport failure does not wait for blocked raw progress fatal`
allows its interceptor to fail immediately after writing the body. The progress
mailbox may still have only queued the observer, so production `discard()` can
legitimately remove it before `callbackEntered` fires. The test then reports a
false failure even though the intended blocked-callback state never existed.

## Decision

Change only the test fixture. Add a latch that prevents the interceptor from
throwing until the raw observer has entered and is blocked. Keep bounded waits as
liveness watchdogs, and release both gates in `finally`. Do not change the
non-waiting production `discard()` behavior.

## Acceptance criteria

- [x] The interceptor cannot fail the transport before `callbackEntered` proves
  the raw observer is running.
- [x] The ordinary transport failure completes while that observer remains
  blocked, then the exact fatal is reported once after release.
- [x] A temporary `discard()` to waiting `cancel()` mutation makes the corrected
  test fail its bounded completion assertion; restoring `discard()` returns it
  to GREEN.
- [x] The focused test passes at least 30 sequential runs, adjacent controls and
  the complete nested Android gates pass, and no production diff remains.
- [x] Independent review reports no unresolved Critical, Important, or Minor
  finding.

## Exclusions

- No production runtime or public API change.
- No timeout-only workaround.
- No iOS source or behavioral change.

## Evidence

- Nested commit `3780d01` changes only `OkHttpTransportTest.kt`; production
  source is byte-identical to `ddd8010`.
- Waiting-cleanup mutation RED: 1/1 failed at the five-second transport
  completion watchdog; restored `discard()` GREEN: 1/1.
- Focused stress `30/30`, full transport class `97/97`, nested tests `673` with
  one existing skip, required gate `73/73`, and `check` all passed.
- Two independent reviewers returned `0 Critical / 0 Important / 0 Minor` and
  `APPROVED`; one reran the focused test from an archived copy.
- Android parent commit `967725f` advances only the gitlink to `3780d01`.
