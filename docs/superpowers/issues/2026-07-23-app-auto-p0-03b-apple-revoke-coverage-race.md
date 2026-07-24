# Stabilize Apple durable-commit revoke delivery under coverage

Status: complete
Labels: test-automation, ios, auth, concurrency, bug
Priority: P0
Phase: P0
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p0-02-canonical-local-unit-gate.md`
Blocks: `docs/superpowers/issues/2026-07-23-app-auto-p0-03-coverage-and-ci.md`

## Symptom

With `-enableCodeCoverage YES`,
`AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication()`
reliably reaches its assertion with events `[begin, signIn, commit, generation]` before
the expected `revoke` event is observable. The non-coverage P0-02 gate passed.

## Public seam

S2 Feature Model/auth-session lifecycle: a failed durable Apple credential commit must
complete revocation before the observable authentication action is considered settled,
and the user must remain in authentication.

## Diagnosis loop

Run the focused XCTest with code coverage enabled on the reference Simulator. Record
the exact command and result in this ticket before proposing a fix.

## TDD slices

1. Minimize the coverage-enabled repro while preserving the missing-at-assertion revoke.
2. Rank and test 3-5 falsifiable task-lifetime/settlement hypotheses.
3. Add a deterministic regression at the S2 lifecycle seam without polling sleeps.
4. Apply the smallest behavior fix, then rerun focused coverage and the full
   non-coverage App unit gate.

## Acceptance criteria

- A failed durable commit completes exactly one revoke before the action settles.
- Authentication remains active and no stale session is committed.
- The test synchronizes on the public lifecycle outcome, not scheduler timing.
- Independent Spec and Standards review has no unresolved P0-P3 finding.

## Diagnosis and TDD evidence

Reference destination:
`platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F`
(`Mavio Option C TDD`, iOS 26.5).

Ranked hypotheses and results:

1. The failed-commit branch settles `appleIsSubmitting` before awaiting revoke, so
   coverage instrumentation can expose the later revoke as missing at the assertion.
   Confirmed by the original coverage repro and the continuation-driven RED.
2. The revoke itself is lost under coverage. Rejected: the deterministic probe observed
   revoke start exactly once; only its completion happened after the public action had
   already settled.
3. Polling `appleIsSubmitting` is a valid proxy for revoke completion. Rejected: the
   original implementation set it to `false` before the revoke call.
4. Leaving the initial page while revoke is suspended cannot affect revoke delivery.
   Rejected by a second RED: the revoke inherited the cancelled Apple task.
5. A stale task can still emit the failed-commit toast after page exit. Prevented by
   checking the current task ID only after revoke completes; the generation check still
   controls whether a current task may show the warning.

Original coverage repro:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-repro \
  -enableCodeCoverage YES \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication
```

Result: **TEST FAILED**. The assertion observed
`[begin, signIn, commit, generation]` instead of
`[begin, signIn, commit, generation, revoke]`.

Deterministic RED:

- `AuthenticationProbe` suspended revoke completion with checked continuations.
- Before revoke completion, the test observed one revoke start but
  `appleIsSubmitting == false`; the new assertion failed.
- A page-exit slice then observed the suspended revoke running with cancellation,
  proving that merely reordering the direct await was insufficient.
- No sleep or polling is used by either regression.

## Implementation

- The Apple failed durable-commit branch now waits for an unstructured revoke task.
  Page exit can cancel the UI action without cancelling revoke delivery.
- Only after revoke returns does the branch validate the task ID, query current
  generation state, validate the task ID again, and settle `appleIsSubmitting`.
- Generation is evaluated after revoke rather than cached across the async cleanup
  window, closing the review-discovered TOCTOU. A stale task or generation returns
  without a toast.
- Registration and email-login paths are unchanged.

## GREEN verification

Coverage-enabled focused tests, five iterations:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-iterations \
  -enableCodeCoverage YES \
  -test-iterations 5 \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringFailedCommitDoesNotCancelRevokeOrShowStaleToast
```

Result: **TEST SUCCEEDED**, 10/10 executions passed.

Coverage-disabled focused tests:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-no-coverage \
  -enableCodeCoverage NO \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringFailedCommitDoesNotCancelRevokeOrShowStaleToast
```

Result: **TEST SUCCEEDED**, 2/2 passed.

Related model regression:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-auth-suite \
  -enableCodeCoverage NO \
  -only-testing:MavioTests/AuthenticationFlowModelTests
```

Result at the initial implementation checkpoint: **TEST SUCCEEDED**, 47/47 passed.

## Review remediation: generation TOCTOU

The first independent Spec and Standards review found a shared P2: reading
`generationIsCurrent` before the suspended revoke cached authority across an async
cleanup window. The Spec review also found that the canonical non-coverage App unit
gate had not been run.

Deterministic TOCTOU RED:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-toctou-red \
  -enableCodeCoverage YES \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleGenerationBecomingStaleDuringRevokeSuppressesToast
```

While revoke was suspended, the mutable probe changed generation from current to
stale. Result: **TEST FAILED** with all three intended signals:

- observed `generation` before `revoke`;
- final event order was `generation, revoke` rather than `revoke, generation`;
- the stale flow emitted `Something went wrong. Please try again.` instead of no toast.

A second continuation-driven RED suspended the post-revoke generation query and
exited the page:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-second-check-red \
  -enableCodeCoverage YES \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringGenerationCheckSuppressesStaleToast
```

Result: **TEST FAILED** because the abandoned task emitted the stale warning after
the generation query returned. This proves the need for the second task-ID fence.

The remediated product order is:

1. await revoke in an unstructured task;
2. validate the Apple task ID;
3. await the current generation state;
4. validate the Apple task ID again;
5. finish and show the warning only for a current generation.

Remediation GREEN, coverage enabled for five iterations:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-remediation-iterations \
  -enableCodeCoverage YES \
  -test-iterations 5 \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringFailedCommitDoesNotCancelRevokeOrShowStaleToast \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleGenerationBecomingStaleDuringRevokeSuppressesToast \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringGenerationCheckSuppressesStaleToast
```

Result: **TEST SUCCEEDED**, 20/20 executions passed.

The same four focused tests passed 4/4 with `-enableCodeCoverage NO`, and the updated
`AuthenticationFlowModelTests` suite passed 49/49.

Canonical non-coverage whole-App gate:

```sh
MAVIO_IOS_TEST_DESTINATION='platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
MAVIO_APP_TEST_LOG_DIR=/tmp/mavio-p0-03b-canonical-gate-20260723 \
Scripts/run-app-unit-tests.sh
```

Result: **PASS**.

- MavioTests: discovered/executed 1340/1340; passed 1335; allowed real-backend
  skips 5; failed 0.
- MavioNetwork: 673/673 passed.
- MavioTennisAnalysis: 29/29 passed.
- MavioBackendSmoke: 27/27 passed.
- Evidence summary:
  `/tmp/mavio-p0-03b-canonical-gate-20260723/summary.txt`.

## Review remediation: causal task retirement

The Standards re-review found a P2 in
`testApplePageExitDuringGenerationCheckSuppressesStaleToast`: one `Task.yield()`
after probe completion did not prove that the Apple task had consumed the generation
result and executed its second task-ID fence.

The model initializer now accepts a default no-op `onAppleActionRetired` lifecycle
observer. `submitApple()` captures it and invokes it from the Apple task closure's
`defer`. Tests can therefore wait until the action has actually returned through its
fence before asserting the absence of a stale toast. This observer does not expose task
IDs and does not change production call sites.

Mutation RED:

1. Remove the second task-ID fence after the generation query.
2. Run the page-exit test with the retirement expectation:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-retirement-mutation-red \
  -enableCodeCoverage YES \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringGenerationCheckSuppressesStaleToast
```

Result: **TEST FAILED** after the retirement event, because the mutated branch emitted
`Something went wrong. Please try again.`. The fence was then restored. This proves
that the test cannot pass before the Apple task consumes the generation return.

No single-yield synchronization, polling loop, or timed sleep remains in either
failed-commit page-exit regression. XCTest's bounded fulfillment waits only on the
causal retirement event.

Coverage-enabled GREEN, four focused tests for five iterations:

```sh
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -derivedDataPath /tmp/mavio-p0-03b-retirement-green-iterations \
  -enableCodeCoverage YES \
  -test-iterations 5 \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringFailedCommitDoesNotCancelRevokeOrShowStaleToast \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testAppleGenerationBecomingStaleDuringRevokeSuppressesToast \
  -only-testing:MavioTests/AuthenticationFlowModelTests/testApplePageExitDuringGenerationCheckSuppressesStaleToast
```

Result: **TEST SUCCEEDED**, 20/20 executions passed.

The non-coverage `AuthenticationFlowModelTests` suite passed 49/49.

Because the initializer gained the lifecycle observer seam, the canonical whole-App
gate was rerun rather than reusing the earlier evidence:

```sh
MAVIO_IOS_TEST_DESTINATION='platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
MAVIO_APP_TEST_LOG_DIR=/tmp/mavio-p0-03b-retirement-canonical-gate-20260723 \
Scripts/run-app-unit-tests.sh
```

Result: **PASS**.

- MavioTests: discovered/executed 1340/1340; passed 1335; allowed real-backend
  skips 5; failed 0.
- MavioNetwork: 673/673 passed.
- MavioTennisAnalysis: 29/29 passed.
- MavioBackendSmoke: 27/27 passed.
- Evidence summary:
  `/tmp/mavio-p0-03b-retirement-canonical-gate-20260723/summary.txt`.

## Final review

Independent Spec and Standards re-review both passed with no unresolved P0-P3
findings.

Final canonical evidence:

- Summary:
  `/tmp/mavio-p0-03b-retirement-canonical-gate-20260723/summary.txt`
- MavioTests: 1340/1340 executed; 1335 passed; 5 allowed real-backend skips;
  0 failed.
- MavioNetwork: 673/673 passed.
- MavioTennisAnalysis: 29/29 passed.
- MavioBackendSmoke: 27/27 passed.

`git diff --check` passes for all three ticket-scoped files.
