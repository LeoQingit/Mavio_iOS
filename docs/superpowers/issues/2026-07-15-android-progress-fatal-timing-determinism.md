# Make Android raw-progress fatal timing coverage deterministic

Status: ready-for-agent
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

- [ ] The interceptor cannot fail the transport before `callbackEntered` proves
  the raw observer is running.
- [ ] The ordinary transport failure completes while that observer remains
  blocked, then the exact fatal is reported once after release.
- [ ] A temporary `discard()` to waiting `cancel()` mutation makes the corrected
  test fail its bounded completion assertion; restoring `discard()` returns it
  to GREEN.
- [ ] The focused test passes at least 30 sequential runs, adjacent controls and
  the complete nested Android gates pass, and no production diff remains.
- [ ] Independent review reports no unresolved Critical, Important, or Minor
  finding.

## Exclusions

- No production runtime or public API change.
- No timeout-only workaround.
- No iOS source or behavioral change.
