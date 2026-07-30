# Stabilize account-admission loading Toast under coverage

Status: complete
Labels: test-automation, ios, account, concurrency, bug
Priority: P0
Phase: P0
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p0-02-canonical-local-unit-gate.md`
Blocks: `docs/superpowers/issues/2026-07-23-app-auto-p0-03-coverage-and-ci.md`

## Symptom

With `-enableCodeCoverage YES`,
`AccountAdmissionTests/testAdmissionOwnedTransientFlightShowsExactLoadingToastOnce()`
reliably observes two loading-Toast invocations instead of `baseline + 1`. The same
suite passed in the non-coverage P0-02 gate.

## Public seam

S2 Feature Model: an account-admission action may present exactly one observable
loading Toast for one owned transient flight. Do not test private methods or mutate
View state.

## Diagnosis loop

Run the focused XCTest with code coverage enabled on the reference Simulator. Record
the exact command and result in this ticket before proposing a fix.

### RED evidence

The existing minimized 13-process coverage loop failed in 9 of 13 independent
processes. The failure was reproduced again before changing the test:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'id=6B868684-350A-4714-A9BA-B0528C4D0025' \
  -only-testing:'MavioTests/AccountAdmissionTests/testAdmissionOwnedTransientFlightShowsExactLoadingToastOnce()' \
  -parallel-testing-enabled NO \
  -enableCodeCoverage YES \
  CODE_SIGNING_ALLOWED=NO
```

Result: `TEST FAILED`; `AccountAdmissionTests.swift:187` observed `2` Toast
sleep invocations where the unsynchronized baseline expected `1`.

### Falsifiable hypotheses

1. The product applies one refresh outcome twice. Falsified: the joined action and
   profile calls share the same second current-user load, while the two observed
   sleeps span two distinct Toast presentations.
2. The joining profile action starts a third load. Falsified: the load probe reaches
   exactly the second flight and both callers complete from that flight.
3. Coverage reverses the initiating owner. Falsified by the mirrored
   admission-owned and profile-owned tests, which explicitly establish the owner
   before starting the joiner.
4. `waitForCurrentUserRefreshForTesting()` also waits for Toast timer startup.
   Falsified: `presentToast` publishes the Toast and starts its timer in a separate
   task, so refresh completion can precede the injected sleep invocation.
5. The test samples an asynchronous side effect without its observable boundary.
   Confirmed: coverage instrumentation widens the interval in which the bootstrap
   Toast is visible but its sleep probe has not yet recorded invocation 1. The test
   then sees the bootstrap and second-flight timers together.

The fault is test synchronization, not account-admission coalescing behavior.

## TDD slices

1. [x] Minimize the coverage-enabled repro while preserving the duplicate observable
   Toast.
2. [x] Rank and test 3-5 falsifiable concurrency/ownership hypotheses.
3. [x] Turn the minimal repro into a deterministic regression at the S2 seam.
4. [x] Apply the smallest test-synchronization fix and rerun focused and related-suite
   coverage/non-coverage tests.

### GREEN change

`AdmissionToastSleepProbe` now exposes a continuation-based
`waitForInvocationCount(_:)`, matching the established `ToastSleepProbe` boundary in
`AppSessionViewStateTests`. Both owner-direction tests wait for bootstrap invocation
1 before taking the baseline and wait for `baseline + 1` after the second flight.
There is no time-based sleep or polling, no product change, and no admission action
is coalesced by the test fix.

### GREEN verification

The following two focused tests were run together with coverage enabled in 13
independent `xcodebuild` processes:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'id=6B868684-350A-4714-A9BA-B0528C4D0025' \
  -only-testing:'MavioTests/AccountAdmissionTests/testAdmissionOwnedTransientFlightShowsExactLoadingToastOnce()' \
  -only-testing:'MavioTests/AccountAdmissionTests/testProfileOwnedTransientFlightUpgradesToAdmissionFeedbackWhenAdmissionJoins()' \
  -parallel-testing-enabled NO \
  -enableCodeCoverage YES \
  CODE_SIGNING_ALLOWED=NO
```

Result: **13/13 processes passed**, two tests and zero failures per process.

The same focused command with `-enableCodeCoverage NO` passed: two tests, zero
failures. The complete related suite was also run in both modes:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'id=6B868684-350A-4714-A9BA-B0528C4D0025' \
  -only-testing:'MavioTests/AccountAdmissionTests' \
  -parallel-testing-enabled NO \
  -enableCodeCoverage YES \
  CODE_SIGNING_ALLOWED=NO

xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'id=6B868684-350A-4714-A9BA-B0528C4D0025' \
  -only-testing:'MavioTests/AccountAdmissionTests' \
  -parallel-testing-enabled NO \
  -enableCodeCoverage NO \
  CODE_SIGNING_ALLOWED=NO
```

Results: coverage **10/10 passed**; non-coverage **10/10 passed**.

### Independent review

- Spec review: **PASS**, with no unresolved P0-P3 finding.
- Standards review: **PASS**, with no unresolved P0-P3 finding.

## Acceptance criteria

- [x] One owned transient flight produces exactly one loading Toast under both
  instrumented and non-instrumented execution.
- [x] The test waits on an observable completion boundary rather than timing or
  sleeps.
- [x] No legitimate separate admission action is coalesced.
- [x] Independent Spec and Standards review has no unresolved P0-P3 finding.
