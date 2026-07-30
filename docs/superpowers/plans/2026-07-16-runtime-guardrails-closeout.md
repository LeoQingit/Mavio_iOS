# Runtime Guardrails And Closeout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make required-test gates fail closed, replace timing-based concurrency controls with deterministic barriers, repair exact mirrors, and close the batch with full local verification.

**Architecture:** Strengthen existing build/test registries rather than adding a new CI system. Each runtime sentinel gets an explicit arrival/release protocol and an exact local required identity; policy-only observations receive coverage without production changes.

**Tech Stack:** Gradle/Kotlin/JUnit 5, SwiftPM/XCTest, shell and Ruby local gate validators.

## Global Constraints

- The approved design at `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md` is authoritative.
- GitHub and remote CI remain excluded.
- No wall-clock negative checks may substitute for a positive arrival handshake.
- Policy-only progress and 429/503 observations receive tests, not production changes.
- Execute `G2-A` once as the controller's pre-phase dependency prerequisite. It
  solely owns the two package and five app baseline omissions; downstream tasks
  add only their own deltas.
- For every mutation guardrail: apply the mutation to old tests/build and record
  its false-green, add/strengthen the control without changing the mutation and
  record the new failure, restore production, run GREEN, then record a bounded
  REFACTOR-or-no-refactor decision and rerun focused/neighbor evidence.
- Parallel work is limited to RED/GREEN in disjoint physical worktrees. Serialize
  validators, nested/parent commits, gitlink updates, reviews, and integrated
  gates.
- Every nested slice uses nested explicit-path commit -> independent nested
  review -> parent explicit gitlink commit -> independent parent review before
  the next same-write-set task.
- Review artifact paths beginning `.superpowers/sdd/reviews/` are rooted at
  `/Users/leoqin/Developer/Mavio/mavio_ios`.

**Integrated registry counts:** Guardrail Task 3 runs after the two P1 Android
network slices and sets the exact network count to `94`. Guardrail Task 8 is the
last Android network registry addition and sets the final batch count to `114`.
These values supersede isolated-baseline count examples later in this plan.


Date: 2026-07-16

Source of truth: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`

## Goal

Close `NG-1`, `G1-A`, `G1-B`, `G1-C`, `G2-A`, and `G2-B`; retain the approved iOS post-commit progress behavior; and add Android terminal-attempt failure-gate identity coverage. This is an implementation map only. It does not authorize any GitHub, remote-CI, product-policy, or excluded runtime work.

## Baseline And Ownership

- Approved iOS root baseline: `c07695a75db5925a85db5ca12f75bfab4e1c0113`.
- Current iOS root: `c2ee80c12e149decbf1e8b8e2101268498d3a089`; the only committed delta from the approved root baseline is the approved batch design document.
- iOS package: `f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71`.
- Android root: `3df06eb34284edc5d7b960b012d6958cac7b67ba`.
- Android network module: `a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8`.
- The 18 pre-existing modified iOS issue/plan documents are user-owned. Do not revert, reformat, stage, or edit them.
- Re-resolve line numbers after preceding tasks; symbols and exact identities below are binding.

## Binding Exclusions

Do not modify or use as a remediation target:

- Any `.github/**` file in either repository.
- Remote CI, branch protection, checkout pins, GitHub Actions, or Android GitHub configuration.
- URL/host/path/base-URL defenses, callback/decode hard deadlines, replay JSON encoding, logging/privacy hardening, Gemini upload limits, proactive-refresh amplification, TLS pinning, the 256 KiB error-body policy, growing uploads crossing 2 GiB, synchronous old iOS refresh-transport shutdown, retired sign-out EOF draining, `AppNetworkEnvironmentProvider`, or unrealistic-volume defenses.
- Production progress ordering or 429/503 auth-context behavior. These are controls-only slices.

The excluded GitHub files still serve as unchanged inputs to local validators:

- iOS: `.github/CODEOWNERS`, `.github/network-ci/android-ref.txt`, `.github/workflows/network-unit.yml`, `.github/workflows/network-real-backend.yml`.
- Android: `.github/CODEOWNERS`, `.github/network-ci/ios-ref.txt`, `.github/workflows/network-unit.yml`.

`Scripts/validate-network-ci-config.rb` may change only in its local iOS required-registry parsing and mutation probes. Do not change its workflow, pin, CODEOWNERS, remote-CI, or Android-GitHub assertions. Leave Android `Scripts/validate-network-ci-config*.sh` unchanged.

## Label Map

| ID | Exact scope |
| --- | --- |
| `NG-1` | Android `requiredNetworkTests` and `requiredAppNetworkingTests` fail open as `NO-SOURCE`. |
| `G1-A` | iOS and Android transition-first tests acknowledge worker scheduling rather than actual controller-lock contention. |
| `G1-B` | Android inherited request-epoch branch lacks committed success and committed ordinary-failure recovery tests. |
| `G1-C` | Android sign-out/new-login tests use MockWebServer wall-clock header delays instead of response-release barriers. |
| `G2-A` | iOS validator mirrors are stale and compare sampled identities instead of complete exact sets. |
| `G2-B` | Per the approved spec, iOS lacks a direct inherited committed ordinary-failure regression. |
| iOS progress control | Preserve terminal `1.0` after outcome commit and prove a transition from the terminal callback cannot discard committed success. |
| Android terminal gate | Preserve whole-context 429/503 reacquisition and prove terminal attempt 3's gate owns the final 401 report. |

## Registry Ownership Map

This section identifies owners and task deltas only. The orchestration plan's
authoritative registry ledger supplies every executable boundary and final.

### Android network

- Authority: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`, `requiredNetworkTests`, currently 86 class-qualified identities.
- Execution task: `:mavio-network:requiredNetworkTests`.
- `check` owner: `:mavio-network:check` depends on the required task, Jacoco verification, and critical-target presence.
- Independent mirror and mutation validator: `mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`, `ExpectedRequiredTestGroups`, `ExpectedRequiredIdentityCount`, and `requiredRegistryProblems`.
- Controller boundaries for this plan are `92 -> 94` at `G1-B` and
  `113 -> 114` at terminal-gate registration.

### Android app networking

- Authority: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`, `requiredAppNetworkingTests`, currently 76 class-qualified identities.
- Execution task: `:mavio-app-networking:requiredAppNetworkingTests`.
- `check` owner: `:mavio-app-networking:check` depends on the required task, Jacoco verification, and critical-target presence.
- Independent mirror and mutation validator: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`, `ExpectedRequiredTestGroups`, `ExpectedRequiredIdentityCount`, and `requiredRegistryProblems`.
- This plan adds no app identity. After login tasks, live/mirror remain `80/80`;
  `G1-A` and the required `G1-C` identity already exist exactly.

### iOS package

- Live authority: `Scripts/run-network-unit-tests.sh`, `ios_package_required_swift_test_filters`, currently 43 filters.
- Exact execution guard: `assert_ios_package_swift_tests_executed`; it uses `swift test list`, an anchored escaped filter, and exactly one passing test.
- Independent mirror: `Scripts/validate-network-ci-config.rb`, currently the local `required_filters` array in `assert_ios_package_swift_test_guard_behavior`.
- Current mirror is 41 and omits:
  - `NetworkRequestEpochLeaseTests/testRefreshSuccessCommittedBeforeFinishTimeRetirementIsDelivered`
  - `NetworkRequestEpochLeaseTests/testEscapedChildBorrowKeepsLeaseFencedUntilChildFinishes`
- `G2-A` establishes `43/43`. Earlier phase tasks move the package to `51/51`;
  `G2-B` moves it to `52/52` and the progress control to final `53/53`.

### iOS app

- Unit authority: `Scripts/run-network-unit-tests.sh`, `assert_ios_app_xctest_executed`, currently 58 `NetworkWiringTests` identities plus two `RealBackendConfigurationTests` identities.
- Coverage authority: `Scripts/run-network-coverage.sh`, `assert_ios_app_coverage_xctest_executed`, the same 58 `NetworkWiringTests` identities.
- Independent mirror: `Scripts/validate-network-ci-config.rb`, `IOS_APP_NETWORK_WIRING_REQUIRED_TESTS`, currently 53 identities.
- Missing mirror identities, all retained by `G1-A`:
  - `testTransitionLinearizesBeforeConcurrentLeaseFinish()`
  - `testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed()`
  - `testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed()`
  - `testLosingLeaseFinishPublishesRetirementBeforeTransitionCancellationLoop()`
  - `testLeaseFinishLinearizesBeforeLaterTransition()`
- `G2-A` establishes `58/58/58`; login later moves all three to final
  `62/62/62`.

### Task 1: NG-1 Android Fail-Closed Required Tasks

**Files**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

**Build design**

- Add ordinary non-`Test` tasks named `verifyRequiredNetworkTestInventory` and `verifyRequiredAppNetworkingTestInventory`.
- Each verifier depends on its module's `testClasses` task.
- Each verifier rejects an empty required map and verifies every class owner in the map has:
  - `src/test/kotlin/<class-name-as-path>.kt`
  - `<configured required Test task testClassesDirs>/<class-name-as-path>.class`
- Read the downstream required task's configured `testClassesDirs`, not a fresh `sourceSets.test` snapshot. This makes an external override to an empty file collection observable.
- Emit stable errors beginning `Missing required network test class owner(s):` and `Missing required app-networking test class owner(s):`.
- Make `requiredNetworkTests` and `requiredAppNetworkingTests` depend on their verifier.
- Keep `isFailOnNoMatchingTests`, `TestListener`, and `remainingRequiredTests` checks. They still protect partial method loss after class presence passes.

**TDD**

1. RED: clean each module and execute its required task while excluding test compilation. Record baseline exit 0 and `NO-SOURCE`.
2. RED: extend both smoke tests to require the verifier task name, required-task dependency, compiled-owner check, and stable error. Run the focused smoke tests and observe failure because the verifier tasks are absent.
3. GREEN: add both ordinary verifier tasks and dependencies.
4. GREEN: repeat the no-source probes. Each must exit non-zero from the verifier and must not report `BUILD SUCCESSFUL`.
5. GREEN: run both unmodified required tasks; all exact identities must execute successfully.
6. REFACTOR: keep the two small module-local implementations. Do not introduce `buildSrc`, TestKit, a plugin, or a cross-module abstraction.
7. Commit nested network paths first, require `CLEAN` review at
   `.superpowers/sdd/reviews/guardrails-task-1-network.md`, then commit the
   parent app files plus reviewed `mavio-network` gitlink and require a different
   parent review at `.superpowers/sdd/reviews/guardrails-task-1-parent.md`.

**Commands**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home

./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:clean :mavio-network:requiredNetworkTests \
  -x :mavio-network:compileTestKotlin \
  -x :mavio-network:compileTestJava \
  --rerun-tasks

./gradlew --no-daemon --dependency-verification strict \
  :mavio-app-networking:clean :mavio-app-networking:requiredAppNetworkingTests \
  -x :mavio-app-networking:compileTestKotlin \
  -x :mavio-app-networking:compileTestJava \
  --rerun-tasks

./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.network check owns required runtime regression tests' \
  --rerun-tasks

./gradlew --no-daemon --dependency-verification strict \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.AppNetworkingGradleSmokeTest.app-networking check owns required auth wiring tests without hijacking focused test runs' \
  --rerun-tasks
```

### Task 2: G1-A Positive Controller-Lock Contention

**Files**

- Modify: `Mavio/Networking/SessionEpochController.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/SessionEpochController.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/SessionEpochControllerTest.kt`
- Registry identities stay unchanged. The already-landed `G2-A` prerequisite
  owns the iOS validator mirror baseline.

**Hook design**

- Retain the existing transition hooks:
  - `afterClosingAdmissionBeforeRetiringLeasesForTesting`
  - `beforeInvokingRetiredLeaseCancellationsForTesting`
- Add one contention observer for lease activity check and one for lease finish on each platform. Suggested exact names:
  - iOS: `afterContendedLeaseCheckForTesting`, `afterContendedLeaseFinishForTesting`
  - Android: `afterContendedLeaseCheckForTesting`, `afterContendedLeaseFinishForTesting`
- The observer must run only after `NSLock.try()` or `ReentrantLock.tryLock()` has failed against the transition-held controller lock, then the operation blocks on the normal lock acquisition. A hook immediately before the lock attempt is insufficient.
- Preserve native lock ownership and existing state checks; the hook is test-only evidence of actual contention.

**Tests**

- Strengthen existing iOS:
  - `testTransitionLinearizesBeforeConcurrentLeaseFinish`
  - `testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed`
- Strengthen existing Android:
  - `transition linearizes before concurrent lease finish()`
  - `transition linearizes before outcome commit while lease remains borrowed()`
- Replace `finishStarted`/`commitStarted` plus 100 ms absence assertions with `finishContended`/`commitContended` positive acknowledgments from the failed-try hook.
- Release transition only after the positive contention acknowledgment.
- Retain one-second waits only as deadlock guards for positive signals and joins.
- Retain inverse controls unchanged: commit-first, finish-first, and losing-finish retirement publication.

**TDD**

1. OLD FALSE-GREEN: temporarily route check or finish through lease-local state
   without the controller lock. Run the unchanged timing-based tests and record
   that they pass incorrectly under this mutation.
2. NEW FAILS: keep the same mutation, add the failed-try contention observers,
   and rewrite each transition-first test to require its positive contention
   signal before release. Record failure for missing contention acknowledgment.
3. GREEN: restore real controller-lock acquisition while retaining the new
   observers and tests; run both transition-first tests and all three inverse
   controls on both platforms.
4. REFACTOR: share only a tiny private lock-acquisition helper within each
   controller if it removes duplicate try/observe/block/unlock logic; otherwise
   record `no refactor needed`. Rerun the exact commands.
5. Commit/review the iOS root Task 2 paths, then separately commit/review the
   Android parent Task 2 paths. Write clean reviews to
   `.superpowers/sdd/reviews/guardrails-task-2-ios.md` and
   `.superpowers/sdd/reviews/guardrails-task-2-android.md` before continuing.

**Commands**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
DESTINATION="${MAVIO_IOS_TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 16}"
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination "$DESTINATION" \
  -only-testing:MavioTests/NetworkWiringTests/testTransitionLinearizesBeforeConcurrentLeaseFinish \
  -only-testing:MavioTests/NetworkWiringTests/testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed \
  -only-testing:MavioTests/NetworkWiringTests/testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed \
  -only-testing:MavioTests/NetworkWiringTests/testLosingLeaseFinishPublishesRetirementBeforeTransitionCancellationLoop \
  -only-testing:MavioTests/NetworkWiringTests/testLeaseFinishLinearizesBeforeLaterTransition \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO

cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew --no-daemon --dependency-verification strict \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.SessionEpochControllerTest.transition linearizes before outcome commit while lease remains borrowed' \
  --tests 'com.mavio.app.networking.SessionEpochControllerTest.outcome commit linearizes before later transition while lease remains borrowed' \
  --tests 'com.mavio.app.networking.SessionEpochControllerTest.transition linearizes before concurrent lease finish' \
  --tests 'com.mavio.app.networking.SessionEpochControllerTest.losing lease finish publishes retirement before transition cancellation loop' \
  --tests 'com.mavio.app.networking.SessionEpochControllerTest.lease finish linearizes before later transition' \
  --rerun-tasks
```

### Task 3: G1-B Android Inherited Committed Outcomes

**Files**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkRequestEpochLeaseTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- No production change is expected in `NetworkClient.kt`.

**Tests and existing hook**

- Add exact tests:
  - `inherited committed success survives retirement before request epoch cleanup()`
  - `inherited committed ordinary failure survives retirement before request epoch cleanup()`
- Construct `NetworkRequestEpoch(authSession, inheritedLease)` and invoke `refreshTokenIfNeeded()` through `withContext` so `NetworkClient.withRequestEpoch` uses the inherited branch.
- Reuse `NetworkClient.afterRequestEpochOutcomeCommittedForTesting`, which is invoked after `committedOutcome.set(outcome)` in both inherited and fresh branches.
- Retire the inherited lease from that hook.
- Assert exact success value or `assertSame` ordinary-error identity, `authSession.acquireCount == 0`, and inherited lease `finishCount == 0`.
- Add both identities to `requiredNetworkTests` and `ExpectedRequiredTestGroups`;
  update the controller boundary from `92` to `94`.

**TDD**

1. OLD FALSE-GREEN: remove only the inherited branch's
   `committedOutcome.set(outcome)`, run the unchanged
   `NetworkRequestEpochLeaseTest` class with
   `./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.NetworkRequestEpochLeaseTest' --rerun-tasks`,
   and record that it passes incorrectly.
2. NEW FAILS: keep the same mutation, add both inherited tests, and record their
   retirement-cancellation failures while existing fresh committed-outcome
   controls remain green.
3. GREEN: restore the inherited committed-outcome write; both new tests pass
   without production redesign.
4. Add both live registry entries first; confirm the smoke mirror reports two
   extras. Add both mirror entries and set the controller count to `94`.
5. REFACTOR: no production refactor is expected; record `no refactor needed` and
   rerun focused, full-class, required, and smoke commands.
6. Commit the three nested paths, obtain `CLEAN` review at
   `.superpowers/sdd/reviews/guardrails-task-3-nested.md`, then commit only the
   parent gitlink and obtain a different review at
   `.superpowers/sdd/reviews/guardrails-task-3-parent.md`.

**Commands**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.inherited committed success survives retirement before request epoch cleanup' \
  --tests 'com.mavio.network.NetworkRequestEpochLeaseTest.inherited committed ordinary failure survives retirement before request epoch cleanup' \
  --rerun-tasks

./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:requiredNetworkTests \
  --rerun-tasks
```

### Task 4: G1-C Android Deterministic Sign-Out Response Release

**Files**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Required identity remains `sign out sends retired A token and preserves newer B login()`; no registry or mirror change is needed.

**Barrier design**

- Add private test helper `SignOutResponseBarrierDispatcher : okhttp3.mockwebserver.Dispatcher`.
- Store the `RecordedRequest`, complete a `CompletableDeferred<RecordedRequest>` named `requestArrived`, then block the dispatcher thread on a `CountDownLatch` named `releaseResponse` before returning the configured `MockResponse`.
- Always release the latch from `finally` to prevent MockWebServer shutdown deadlock.
- Add a `withTestingApiMockServer(dispatcher, block)` overload that preserves the existing fixed debug host, scoped `ProxySelector`, port ownership, and shutdown cleanup.
- Remove `setHeadersDelay` from these three controls:
  - `sign out preserves newer session when local generation changes before response()`
  - `sign out sends retired A token and preserves newer B login()`
  - `sign out matches shared app auth session fixtures()` for fixture cases with `replacementTokenBeforeResponse`
- Install or commit token B only after `requestArrived.await()`, then release the response and await sign-out.
- Keep request path, method, Authorization, final token, and login-required assertions.

**TDD**

1. OLD FALSE-GREEN: temporarily move local retirement after transport or add an
   unconditional post-response clear, then run the unchanged delay-based tests
   and record that they pass incorrectly under the mutation.
2. NEW FAILS: keep the same mutation, replace delays with the arrival/release
   barrier, and record deterministic B-preservation failures.
3. GREEN: restore pre-transport retirement and generation-bound cleanup; run the
   required A/B test, adjacent non-fixture test, and fixture consumer repeatedly
   with no header delays.
4. REFACTOR: use one dispatcher helper for all three tests, or record
   `no refactor needed`; rerun the exact command.
5. Commit only the parent Task 4 test path and obtain independent review at
   `.superpowers/sdd/reviews/guardrails-task-4-parent.md`.

**Command**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew --no-daemon --dependency-verification strict \
  :mavio-app-networking:test \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out preserves newer session when local generation changes before response' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out sends retired A token and preserves newer B login' \
  --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out matches shared app auth session fixtures' \
  --rerun-tasks
```

### Task 5: G2-A Exact iOS Validator Mirrors

**Files**

- Modify only local-registry sections in `Scripts/validate-network-ci-config.rb`.
- Read but do not otherwise refactor `Scripts/run-network-unit-tests.sh` and `Scripts/run-network-coverage.sh` in this task.

**Validator design**

- Add a complete independent package expected set, initially all 43 live filters.
- Synchronize `IOS_APP_NETWORK_WIRING_REQUIRED_TESTS` to all 58 live app identities.
- Parse the live package heredoc and both live app Ruby maps into ordered class-qualified identity lists.
- Reject malformed entries and duplicates before converting to sets.
- Compare complete sets in both directions:
  - package live vs independent package expected
  - app unit live vs `IOS_APP_NETWORK_WIRING_REQUIRED_TESTS`
  - app coverage live vs `IOS_APP_NETWORK_WIRING_REQUIRED_TESTS`
- Report deterministic `missing:` and `extra:` identities; a rename therefore reports one of each.
- Generate synthetic xcresult and SwiftPM fixtures only after structural equality passes.
- Add in-memory parser mutations for each registry family: missing middle, extra, rename, duplicate display name, class move/substitution, malformed token, duplicate declaration, and unterminated map.
- Extend behavior probes to reject skipped, failed, missing, and zero-test app cases. Retain package missing and zero-test probes and add skipped/failed output probes.
- Do not derive the independent expected set from the live registry and do not add a generator or dependency.

**TDD**

1. RED: add exact structural comparisons before synchronizing mirrors. Run the validator and observe app `53/58/58` and package `41/43` failures.
2. GREEN: add the five app and two package omissions to the independent expected sets.
3. RED/GREEN mutation loop: add each malformed/missing/extra/renamed/duplicate/class-substitution probe one at a time and verify the helper rejects it.
4. RED/GREEN behavior loop: add skipped, failed, missing, and zero-test synthetic cases and verify both unit and coverage guards reject them; verify package exact reruns reject missing/skipped/failed/zero.
5. REFACTOR: retain one standard-library parser/comparator shared by the three registry families.
6. Commit only `Scripts/validate-network-ci-config.rb` and obtain independent
   root review at `.superpowers/sdd/reviews/guardrails-task-5-ios.md`. This is
   the sole baseline repair and must be reviewed before any delivery-phase task.

**Commands**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby -c Scripts/validate-network-ci-config.rb
bash -n Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
  ruby Scripts/validate-network-ci-config.rb
```

The full Ruby validator reads unchanged excluded GitHub inputs. A failure caused only by an already-stale checkout pin is reported as an excluded environmental result, not fixed in this batch.

### Task 6: G2-B iOS Inherited Committed Ordinary Failure

**Files**

- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkRequestEpochLeaseTests.swift`
- Modify: `Scripts/run-network-unit-tests.sh`
- Modify: local package expected set in `Scripts/validate-network-ci-config.rb`

**Hook and test**

- Add `afterOutcomeCommittedForTesting` as a member of the existing
  `NetworkRequestEpochPipelineTesting` enum, preserving every existing member;
  do not redeclare the enum. The member is a test-only `@TaskLocal` closure.
- Invoke it after `performWithNetworkRequestEpochLease` has captured success or ordinary failure and completed the final `lease.checkActive()`, but before `lifetime.close()` and `borrow.finish()`.
- Do not use `NetworkRequestEpochContext.afterOperationForTesting`; it runs before the final activity check and is a transition-first hook.
- Add exact test `testInheritedCommittedOrdinaryFailureSurvivesRetirementBeforeRequestEpochCleanup`.
- Enter a matching inherited provider/lease/lifetime context, throw one reference-identifiable ordinary error, retire the inherited lease from the new post-commit hook, and assert the exact same error is delivered.
- Assert no lease reacquisition and no inherited lease finish by the nested wrapper.
- Add the exact filter to the live package registry and independent validator
  set. The controller boundary moves `51 -> 52`.
- This is a test-seam change only; do not alter outcome selection, cleanup order, or cancellation policy.

**TDD**

1. OLD FALSE-GREEN: temporarily convert captured inherited ordinary failure to
   `CancellationError` at the intended post-commit location. Run
   `swift test --package-path Packages/MavioNetwork` against the unchanged
   package suite and record that it passes incorrectly.
2. NEW FAILS: keep the same mutation, add the member to the existing hook enum
   and add the exact ordinary-failure test; record its identity assertion failure
   while committed success remains green.
3. GREEN: restore the shared captured `Result` path and assert exact ordinary
   error identity.
4. Add the live filter first and confirm one validator extra; add the independent
   filter and move `51 -> 52`.
5. REFACTOR: keep the additive hook and shared result path minimal, or record
   `no refactor needed`; rerun focused, package, and required-filter gates.
6. Commit package paths, require `CLEAN` review at
   `.superpowers/sdd/reviews/guardrails-task-6-package.md`, then commit root
   registries plus gitlink and require a different review at
   `.superpowers/sdd/reviews/guardrails-task-6-parent.md`.

**Commands**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests.NetworkRequestEpochLeaseTests/testInheritedCommittedOrdinaryFailureSurvivesRetirementBeforeRequestEpochCleanup$'

swift test --package-path Packages/MavioNetwork \
  --filter NetworkRequestEpochLeaseTests
```

### Task 7: iOS Production-Wrapper Terminal Progress Control

**Files**

- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Scripts/run-network-unit-tests.sh`
- Modify: local package expected set in `Scripts/validate-network-ci-config.rb`
- No production source change.

**Control**

- Strengthen existing `testEpochRetirementFromTerminalProgressObserverDoesNotDiscardCommittedResult` rather than add a duplicate.
- Run through public `NetworkClient.send` with upload progress.
- Keep a real inherited borrow/live epoch registration after the parent outcome commits and before terminal progress runs. The terminal `1.0` callback must call `PipelineEpochAuthSession.transitionAndCancel(to:)` and wait for that synchronous transition to complete.
- Assert decoded success, exactly one terminal `1.0`, no cancellation/failure log, and zero active leases after releasing the retained borrow/lifetime.
- Register the existing exact identity in the package live filter and independent
  validator set. The controller boundary moves `52 -> 53`.
- Preserve the inverse transition-first control `testSendSuccessIsRejectedWhenLeaseRetiresAfterChildOperationCompletes`, which must emit no terminal progress.

**TDD**

1. OLD FALSE-GREEN: move terminal progress before the final epoch activity check
   (or re-check the retired epoch after terminal callback), run the unchanged
   control, and record that it passes incorrectly.
2. NEW FAILS: keep the same mutation, strengthen the control with a live inherited
   registration and synchronous transition, and record cancellation/discard of
   committed success.
3. GREEN: restore terminal progress after `withNetworkRequestEpochLease` returns;
   prove the callback transitions and the committed response returns.
4. Add the live filter first and observe one validator extra; add the independent
   filter and move `52 -> 53`.
5. REFACTOR: no production refactor is expected; record `no refactor needed` and
   rerun the focused and inverse controls.
6. Commit package test path, require `CLEAN` review at
   `.superpowers/sdd/reviews/guardrails-task-7-package.md`, then commit root
   registries plus gitlink and require a different review at
   `.superpowers/sdd/reviews/guardrails-task-7-parent.md`.

**Commands**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests.NetworkPipelineTests/testEpochRetirementFromTerminalProgressObserverDoesNotDiscardCommittedResult$'

swift test --package-path Packages/MavioNetwork \
  --filter '^MavioNetworkTests.NetworkRequestEpochLeaseTests/testSendSuccessIsRejectedWhenLeaseRetiresAfterChildOperationCompletes$'
```

### Task 8: Android Terminal-Attempt 401 Gate Identity

**Files**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- No production source change.

**Control**

- Strengthen existing `terminal 401 after exhausted transport retry budget reports refresh failure once()`.
- Replace its null-gate `ScriptedAuthSession` use with a test-only `PerAttemptFailureGateAuthSession` implementing `AuthSessionAccessContextProvider` and `AuthSessionRefreshFailureContextHandler`.
- Allocate and record a distinct `TokenRefreshFailureReportGate` for each `ReuseIfValid` attempt and return that gate with the old-token auth context.
- Record the gate passed to contextual `handleRefreshFailure`.
- Assert three requests, two retry sleeps, three `ReuseIfValid` accesses, no `ForceRefresh`, old token on all requests, exactly one cleanup, and `assertSame(issuedGates.last(), receivedGate)`.
- Do not carry or merge an earlier gate and do not change 429/503 reacquisition behavior.
- Register the unchanged test identity in `requiredNetworkTests` and
  `ExpectedRequiredTestGroups`; update the controller boundary `113 -> 114`.
- Do not add a duplicate 429 test because 429 and 503 share the same production branch.

**TDD**

1. OLD FALSE-GREEN: make attempt 3 report attempt 1's gate, run the unchanged
   test, and record that its count-only assertions pass incorrectly.
2. NEW FAILS: keep the same mutation, add distinct per-attempt gates and the
   terminal `assertSame`; record failure while report count remains one.
3. GREEN: restore a coherent token-plus-gate context per unforced attempt;
   terminal attempt 3's gate is received.
4. Add the live registry identity first and confirm one smoke extra; add the
   mirror identity and move `113 -> 114`.
5. REFACTOR: keep the helper test-only and minimal, or record
   `no refactor needed`; rerun the exact control and required/smoke gates.
6. Commit nested paths, require `CLEAN` review at
   `.superpowers/sdd/reviews/guardrails-task-8-nested.md`, then commit only the
   parent gitlink and require a different review at
   `.superpowers/sdd/reviews/guardrails-task-8-parent.md`.

**Command**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test \
  --tests 'com.mavio.network.NetworkPipelineTest.terminal 401 after exhausted transport retry budget reports refresh failure once' \
  --rerun-tasks
```

## Integration Order And Gates

Approved dependency/phase order:

1. Before delivery phases: Task 5 `G2-A` dependency prerequisite only. This does
   not relabel it as P1 production or P1 guardrails.
2. Delivery Phase 1 is executed by the production subsystem plans.
3. Delivery Phase 2: Task 1 `NG-1`, Task 2 `G1-A`, Task 3 `G1-B`, Task 4 `G1-C`.
4. Delivery Phases 3 and 4 are executed by the auth/close and transport/upload
   subsystem plans.
5. Delivery Phase 5: Task 6 `G2-B`, Task 7 iOS progress control, Task 8 Android
   terminal-gate identity.

Android network registry edits are serialized at controller boundaries
`92 -> 94` and `113 -> 114`. `TokenRefreshCoordinator.kt` is not part of this
guardrail slice.

### Focused registry and required gates

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-gradle-wrapper.sh
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:requiredNetworkTests \
  :mavio-app-networking:requiredAppNetworkingTests \
  --rerun-tasks

./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:check \
  :mavio-app-networking:check \
  --rerun-tasks
```

### iOS package, app, validator, and coverage gates

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
  ruby Scripts/validate-network-ci-config.rb
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-unit-tests.sh
MAVIO_SKIP_ANDROID=1 bash Scripts/run-network-coverage.sh
```

### Integrated local unit gate

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
MAVIO_NETWORK_STRICT_EVIDENCE=1 \
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
  bash Scripts/run-network-unit-tests.sh
```

- Do not represent an excluded GitHub pin/workflow failure as a guardrail failure or fix it in this batch.
- Report unavailable simulator, JDK, coverage, hardware, or real-backend checks explicitly; do not mark them passing.
- After all local gates, obtain independent spec-compliance and code-quality review for each repository, then a final cross-platform runtime/guardrail review with no unresolved in-scope P1/P2 findings.

## Completion Checklist

- Both Android required tasks fail non-zero when all configured test output is absent.
- G1-A tests prove failed lock acquisition before transition release on both platforms.
- Android inherited committed success and exact ordinary failure are required identities.
- Android sign-out/new-login controls contain no wall-clock response delay.
- iOS validator structurally rejects missing, extra, renamed, duplicate, malformed, and class-substituted identities.
- iOS package live and validator sets both contain 53 identities.
- iOS app unit, coverage, and validator sets all contain the same 62 `NetworkWiringTests` identities.
- iOS inherited committed ordinary failure and terminal-progress transition controls are exact required filters.
- Android network live and mirror registries both contain 114 identities; app live and mirror registries both contain 80.
- Android final 401 reports through the third attempt's exact gate.
- No excluded GitHub/configuration file or user-owned issue/plan document changed.
