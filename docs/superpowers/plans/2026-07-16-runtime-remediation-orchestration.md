# Runtime Remediation Orchestration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Execute every approved P1/P2 runtime and guardrail remediation in dependency-safe order, with isolated platform TDD and an independent review after every repository boundary.

**Architecture:** Seven subsystem plans contain the exact RED/GREEN/REFACTOR steps. This controller is the sole authority for phase order, registry counts, physical-worktree isolation, nested-repository integration, and final evidence; subsystem plans cite this ledger and must not create an alternate count progression.

**Tech Stack:** Swift 6/XCTest/SwiftPM, Kotlin/JVM 17/kotlinx-coroutines/JUnit 5/Gradle, OkHttp 4.12.0, local Markdown issues and plans.

## Global Constraints

- Approved spec: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`.
- Preserve the approved delivery labels and order: P1 production, P1 guardrails, Auth and close P2, Transport and upload P2, then Coverage and governance.
- `G2-A` is an approved dependency prerequisite, not a relabeled delivery phase. Execute it once before phase work; no downstream task may repair its seven baseline omissions.
- Every behavior change uses a behavioral RED against current compiling production, the smallest GREEN, and an explicit REFACTOR-or-no-refactor decision followed by focused and neighboring reruns.
- Parallel work is limited to RED/GREEN work in disjoint physical worktrees with disjoint files. Serialize validators that inspect a sibling repository, all nested and parent commits, every gitlink update, and all integrated gates.
- At every nested boundary use exactly: nested RED/GREEN/REFACTOR -> nested explicit-path commit -> independent nested spec/code review -> parent explicit gitlink commit -> independent parent integration review -> next same-write-set task.
- A task is not cleanly reviewed when either review has an unresolved P1/P2 finding. Review artifacts name the reviewed SHA and exact spec/task section.
- Stage and commit explicit paths only. Never stage or modify the 18 pre-existing user-owned iOS documents listed below.
- Do not push, modify GitHub/remote CI, or implement a binding exclusion from the approved spec.

## Subsystem Plans

1. `docs/superpowers/plans/2026-07-16-login-auth-admission.md`
2. `docs/superpowers/plans/2026-07-16-android-refresh-coordinator-lifecycle.md`
3. `docs/superpowers/plans/2026-07-16-android-okhttp-runtime-containment.md`
4. `docs/superpowers/plans/2026-07-16-ios-refresh-scope-terminality.md`
5. `docs/superpowers/plans/2026-07-16-public-cancellation-retired-signout.md`
6. `docs/superpowers/plans/2026-07-16-android-upload-preflight.md`
7. `docs/superpowers/plans/2026-07-16-runtime-guardrails-closeout.md`

## Authoritative Registry Ledger

This is the only executable count ledger. Every subsystem boundary must use its corresponding row; stale isolated-baseline counts are non-authoritative and must not appear in commands or acceptance criteria.

### Android network

| Boundary | Delta | Exact count |
| --- | ---: | ---: |
| Fixed baseline | - | 86 |
| Coordinator Task 1 | +3 | 89 |
| OkHttp Task 1 | +3 | 92 |
| Guardrails Task 3 | +2 | 94 |
| Coordinator Task 2 | +1 | 95 |
| Coordinator Task 3 | +1 | 96 |
| Coordinator Task 4 | +2 | 98 |
| Coordinator Task 5 | +2 | 100 |
| Public cancellation Task 2 | +4 | 104 |
| OkHttp Task 2 | +2 | 106 |
| OkHttp Task 3 | +2 | 108 |
| Upload Task 1 | +1 | 109 |
| Upload Task 2 | +2 | 111 |
| Public cancellation Task 4 | +2 | 113 |
| Guardrails Task 8 | +1 | 114 |

At every row, `requiredNetworkTests` and `ExpectedRequiredTestGroups` are byte-for-byte equivalent and the smoke test asserts the displayed count.

### Other registries

| Boundary | iOS package live/validator | iOS app unit/coverage/validator | Android app live/mirror |
| --- | ---: | ---: | ---: |
| Fixed baseline | 43/41 | 58/58/53 | 76/76 |
| `G2-A` prerequisite | 43/43 | 58/58/58 | 76/76 |
| Login commit Tasks 3/4 | 43/43 | 61/61/61 | 79/79 |
| Login begin Tasks 1/2 | 43/43 | 62/62/62 | 80/80 |
| iOS refresh-scope task | 45/45 | 62/62/62 | 80/80 |
| Public cancellation Tasks 1/3 | 49/49, then 51/51 | 62/62/62 | 80/80 |
| Guardrails Tasks 6/7 | 52/52, then 53/53 | 62/62/62 | 80/80 |
| Batch final | 53/53 | 62/62/62 | 80/80 |

## Controller Preflight Artifact

Before dispatching `G2-A` or creating any implementation worktree, create the immutable baseline for the 18 user-owned documents:

```bash
set -euo pipefail
cd /Users/leoqin/Developer/Mavio/mavio_ios
ARTIFACTS=.superpowers/sdd/runtime-remediation-artifacts
mkdir -p "$ARTIFACTS"
printf '%s\n' \
  docs/superpowers/issues/2026-07-14-android-accepted-status-full-body.md \
  docs/superpowers/issues/2026-07-14-android-coroutine-dispatcher-support-boundary.md \
  docs/superpowers/issues/2026-07-14-android-logical-progress-failure-ownership.md \
  docs/superpowers/issues/2026-07-14-android-mid-body-disconnect-retry.md \
  docs/superpowers/issues/2026-07-14-android-refresh-post-cleanup-cancellation.md \
  docs/superpowers/issues/2026-07-14-android-required-runtime-exact-mirror.md \
  docs/superpowers/issues/2026-07-14-android-scoped-auth-close-ownership.md \
  docs/superpowers/issues/2026-07-14-android-upload-progress-transport-retry.md \
  docs/superpowers/issues/2026-07-14-ios-accepted-status-full-body.md \
  docs/superpowers/issues/2026-07-14-ios-backend-scanner-linear-work.md \
  docs/superpowers/issues/2026-07-14-ios-refresh-commit-target-identity.md \
  docs/superpowers/issues/2026-07-14-network-runtime-audit-integration.md \
  docs/superpowers/issues/2026-07-15-android-linux-aapt2-verification.md \
  docs/superpowers/issues/2026-07-15-android-progress-fatal-late-cancellation.md \
  docs/superpowers/issues/2026-07-15-android-required-resume-marker-exactness.md \
  docs/superpowers/issues/2026-07-15-android-terminal-progress-fallback-overload.md \
  docs/superpowers/plans/2026-07-14-android-progress-ownership-and-required-gate.md \
  docs/superpowers/plans/2026-07-15-android-final-runtime-governance-followup.md \
  > "$ARTIFACTS/user-owned-documents.txt"
test "$(wc -l < "$ARTIFACTS/user-owned-documents.txt" | tr -d ' ')" = 18
while IFS= read -r doc_path; do shasum -a 256 "$doc_path"; done \
  < "$ARTIFACTS/user-owned-documents.txt" \
  > "$ARTIFACTS/user-owned-documents.before.sha256"
test "$(wc -l < "$ARTIFACTS/user-owned-documents.before.sha256" | tr -d ' ')" = 18
```

Expected: both count assertions exit 0. Preserve `user-owned-documents.before.sha256` through Task 11.

---

### Task 1: Execute The `G2-A` Dependency Prerequisite

**Plan:** Guardrails Task 5 only.

- [ ] Prove package `41/43` and app `53/58/58` structural mirror failures on the unchanged validator.
- [ ] Repair only the two package and five app baseline omissions; reach package `43/43` and app `58/58/58`.
- [ ] Run mutation probes and the validator against committed clean sibling repositories.
- [ ] Commit explicit iOS root paths, obtain independent review, and record the reviewed SHA. Do not label this work P1 production or P1 guardrails.

### Task 2: Delivery Phase 1, Login Commit Admission

**Plan:** Login Tasks 3 and 4 only.

Run iOS and Android RED/GREEN in disjoint physical worktrees if parallelized. Serialize their root commits and reviews. Reach iOS app `61/61/61` and Android app `79/79`.

### Task 3: Delivery Phase 1, Android Scope Ownership

**Plan:** Android coordinator Task 1.

Run the three cross-coordinator REDs, implement pair-local lifecycle, reach Android network `89`, then complete the nested/parent review protocol before Task 4.

### Task 4: Delivery Phase 1, OkHttp Throwable Ownership

**Plan:** OkHttp Task 1.

Prove caller-plus-uncaught double ownership, implement the private outer normalizer, reach Android network `92`, then complete the nested/parent review protocol.

### Task 5: Delivery Phase 2, P1 Guardrails

**Plan:** Guardrails Tasks 1 through 4.

- [ ] Make both Android required tasks fail closed under absent compiled test output.
- [ ] Replace timing-only transition and sign-out controls with positive barriers.
- [ ] Add inherited committed success/failure controls and reach Android network `94`.
- [ ] For every mutation proof, record old-test false-green, new-control failure under the same mutation, restoration, and GREEN.
- [ ] Keep cross-platform RED/GREEN parallel only in disjoint physical worktrees; serialize validators, commits, reviews, and integrated gates.

### Task 6: Delivery Phase 3, Auth And Close P2

**Plans:** Login Tasks 1, 2, and 5; the single merged iOS refresh-scope task; Android coordinator Tasks 2 through 5; public cancellation Tasks 1 and 2.

- [ ] Run login-begin P2 after Phase 1 commit admission; reach iOS app `62/62/62` and Android app `80/80`.
- [ ] Complete the merged iOS package-sentinel/root-registry task; reach package `45/45`.
- [ ] Run coordinator Tasks 2-5 serially; reach Android network `95`, `96`, `98`, then `100`.
- [ ] Add public send/refresh cancellation admission; reach iOS package `49/49` and Android network `104`.
- [ ] Serialize cross-platform validators and all parent/gitlink commits after disjoint RED/GREEN lanes are committed clean.

### Task 7: Delivery Phase 4, Android HTTP/2 Runtime Containment

**Plan:** OkHttp Tasks 2 and 3.

Add the endpoint-level retry-disabled/non-replayable `421` one-wire sentinel while retaining lower-level transport containment coverage; reach Android network `106`, then `108`. Complete the nested/parent protocol after each task.

### Task 8: Delivery Phase 4, Android Upload Preflight

**Plan:** Upload Tasks 1 through 5.

Reach Android network `109`, then `111`; implement UTF-8 byte marker I/O and full pre-progress preflight; run the executable forbidden-DEX-reference assertion and report API-26 runtime availability exactly.

### Task 9: Delivery Phase 4, Mirrored Retired Sign-Out Checkpoint

**Plan:** Public cancellation Tasks 3 through 5.

Cover accepted `204`, accepted `401`, rejected `503`, and ordinary transport failure before and after the checkpoint on both platforms. Preserve exact fatal dominance, reach iOS package `51/51` and Android network `113`, and complete each nested/parent review chain before parity gates.

### Task 10: Delivery Phase 5, Coverage And Governance

**Plan:** Guardrails Tasks 6 through 8.

Run iOS package Tasks 6 and 7 serially to reach `52/52` then `53/53`; run Android Task 8 afterward to reach final network `114`. Each mutation proof records old-test false-green before the strengthened control fails under the same mutation.

### Task 11: Integrated Verification And Multi-Agent Review

Run only after all four repositories are committed at reviewed SHAs and no implementation lane is active. Commands are serialized in the order below; an unavailable environment produces a named `UNAVAILABLE` artifact entry, never a pass.

- [ ] **Create final evidence directory and run iOS gates**

```bash
set -euo pipefail
cd /Users/leoqin/Developer/Mavio/mavio_ios
ARTIFACTS=.superpowers/sdd/runtime-remediation-artifacts
mkdir -p "$ARTIFACTS/review-packages" "$ARTIFACTS/final-reviews"
: > "$ARTIFACTS/unavailable-gates.tsv"
record_unavailable() {
  local gate="$1"
  local reason="$2"
  printf '%s\tUNAVAILABLE\t%s\n' "$gate" "$reason" \
    >> "$ARTIFACTS/unavailable-gates.tsv"
}
swift test --package-path Packages/MavioNetwork 2>&1 | tee "$ARTIFACTS/ios-package-tests.log"
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
  ruby Scripts/validate-network-ci-config.rb 2>&1 | tee "$ARTIFACTS/ios-validator.log"
IOS_UDID=B3796429-F021-4484-B73F-97E53AC80A67
if xcrun simctl list devices available | rg -F "$IOS_UDID"; then
  xcodebuild test -project Mavio.xcodeproj -scheme Mavio \
    -destination "platform=iOS Simulator,id=$IOS_UDID" \
    -only-testing:MavioTests/NetworkWiringTests -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO 2>&1 | tee "$ARTIFACTS/ios-app-tests.log"
  MAVIO_SKIP_ANDROID=1 \
  MAVIO_IOS_TEST_DESTINATION="platform=iOS Simulator,id=$IOS_UDID" \
    bash Scripts/run-network-unit-tests.sh 2>&1 | tee "$ARTIFACTS/ios-unit-gate.log"
  MAVIO_SKIP_ANDROID=1 \
  MAVIO_IOS_TEST_DESTINATION="platform=iOS Simulator,id=$IOS_UDID" \
    bash Scripts/run-network-coverage.sh 2>&1 | tee "$ARTIFACTS/ios-coverage-gate.log"
else
  record_unavailable ios-app-tests "configured simulator $IOS_UDID is absent"
  record_unavailable ios-unit-gate "configured simulator $IOS_UDID is absent"
  record_unavailable ios-coverage-gate "configured simulator $IOS_UDID is absent"
fi
```

Expected: each available command exits 0. The validator prints `network CI configuration ok`; package registry is `53/53`; app registry is `62/62/62`.

Allowed gate names are `ios-app-tests`, `ios-unit-gate`, `ios-coverage-gate`,
`android-required`, `android-full`, `android-assembly`, `android-api26-runtime`,
`android-api26-dex`, `android-shared-parity`, and `integrated-unit-gate`. Do not
use this record for a test failure or missing behavior. Every optional gate uses an explicit
prerequisite branch such as the simulator check above; once admitted, any
nonzero gate command aborts the block through `set -euo pipefail`.

- [ ] **Run Android required, full, release, dependency, and API-26 gates**

```bash
set -euo pipefail
cd /Users/leoqin/Developer/Mavio/mavio_android
export JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
export PATH="$JAVA_HOME/bin:$PATH"
ARTIFACTS=/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts
if [[ ! -x "$JAVA_HOME/bin/java" ]]; then
  printf '%s\tUNAVAILABLE\t%s\n' android-required "JDK missing at $JAVA_HOME" >> "$ARTIFACTS/unavailable-gates.tsv"
  printf '%s\tUNAVAILABLE\t%s\n' android-full "JDK missing at $JAVA_HOME" >> "$ARTIFACTS/unavailable-gates.tsv"
  printf '%s\tUNAVAILABLE\t%s\n' android-assembly "JDK missing at $JAVA_HOME" >> "$ARTIFACTS/unavailable-gates.tsv"
  exit 0
fi
bash Scripts/validate-gradle-wrapper.sh 2>&1 | tee /Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts/android-wrapper.log
bash Scripts/validate-gradle-dependency-verification.sh 2>&1 | tee /Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts/android-dependencies.log
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:requiredNetworkTests :mavio-app-networking:requiredAppNetworkingTests \
  --rerun-tasks 2>&1 | tee /Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts/android-required.log
./gradlew --no-daemon --dependency-verification strict \
  :mavio-network:test :mavio-network:check \
  :mavio-app-networking:test :mavio-app-networking:check \
  --rerun-tasks 2>&1 | tee /Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts/android-full.log
./gradlew --no-daemon --dependency-verification strict \
  :mavio-android-test-host:assembleDebugAndroidTest assembleRelease \
  2>&1 | tee /Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts/android-assembly.log
```

Expected: Android network `114`, Android app `80`, no `NO-SOURCE`, and all available builds/gates exit 0. API-26 device execution remains the exact command in the upload plan and must be logged as PASS or UNAVAILABLE.

- [ ] **Run shared fixture and spec-parity sentinels**

```bash
set -euo pipefail
ARTIFACTS=/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts
MAVIO_NETWORK_CONTRACT_FIXTURES=/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures \
MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 \
  bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork \
  --filter '^MavioNetworkTests\.SessionEpochContractFixtureTests/testRequiredRuntimeScenariosMatchSharedSessionEpochContract$'
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
if [[ -x "$JAVA_HOME/bin/java" ]]; then
  JAVA_HOME="$JAVA_HOME" \
    /Users/leoqin/Developer/Mavio/mavio_android/gradlew -p /Users/leoqin/Developer/Mavio/mavio_android \
    --no-daemon --dependency-verification strict :mavio-network:test \
    --tests 'com.mavio.network.SessionEpochContractFixtureTest.required runtime scenarios match shared session epoch contract' \
    --rerun-tasks
  JAVA_HOME="$JAVA_HOME" \
    /Users/leoqin/Developer/Mavio/mavio_android/gradlew -p /Users/leoqin/Developer/Mavio/mavio_android \
    --no-daemon --dependency-verification strict :mavio-app-networking:test \
    --tests 'com.mavio.app.networking.MavioAPIClientTest.sign out matches shared app auth session fixtures' \
    --rerun-tasks
else
  printf '%s\tUNAVAILABLE\t%s\n' android-shared-parity "JDK missing at $JAVA_HOME" \
    >> "$ARTIFACTS/unavailable-gates.tsv"
fi
```

Expected: fixture mirror prints its exact success line and all three parity sentinels pass.

- [ ] **Run the serialized integrated local unit gate**

```bash
set -euo pipefail
cd /Users/leoqin/Developer/Mavio/mavio_ios
ARTIFACTS=.superpowers/sdd/runtime-remediation-artifacts
IOS_UDID=B3796429-F021-4484-B73F-97E53AC80A67
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home'
if [[ ! -x "$JAVA_HOME/bin/java" ]]; then
  printf '%s\tUNAVAILABLE\t%s\n' integrated-unit-gate "JDK missing at $JAVA_HOME" >> "$ARTIFACTS/unavailable-gates.tsv"
elif ! xcrun simctl list devices available | rg -F "$IOS_UDID"; then
  printf '%s\tUNAVAILABLE\t%s\n' integrated-unit-gate "configured simulator $IOS_UDID is absent" >> "$ARTIFACTS/unavailable-gates.tsv"
else
  MAVIO_NETWORK_STRICT_EVIDENCE=1 \
  MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
  MAVIO_IOS_TEST_DESTINATION="platform=iOS Simulator,id=$IOS_UDID" \
    bash Scripts/run-network-unit-tests.sh 2>&1 | tee "$ARTIFACTS/integrated-unit-gate.log"
fi
```

Expected: all iOS package/app and Android network/app phases execute without a
skip variable and pass. An unavailable simulator/JDK prerequisite is recorded
as unavailable in the artifact and is not represented as passing.

- [ ] **Verify gitlinks, worktree evidence, and the 18 document checksums**

```bash
set -euo pipefail
cd /Users/leoqin/Developer/Mavio/mavio_ios
ARTIFACTS=.superpowers/sdd/runtime-remediation-artifacts
test "$(git -C Packages/MavioNetwork rev-parse HEAD)" = "$(git rev-parse HEAD:Packages/MavioNetwork)"
test "$(git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network rev-parse HEAD)" = "$(git -C /Users/leoqin/Developer/Mavio/mavio_android rev-parse HEAD:mavio-network)"
git status --porcelain=v1 --untracked-files=all > "$ARTIFACTS/ios-root.status"
git -C Packages/MavioNetwork status --porcelain=v1 --untracked-files=all > "$ARTIFACTS/ios-package.status"
git -C /Users/leoqin/Developer/Mavio/mavio_android status --porcelain=v1 --untracked-files=all > "$ARTIFACTS/android-root.status"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --porcelain=v1 --untracked-files=all > "$ARTIFACTS/android-network.status"
test ! -s "$ARTIFACTS/ios-package.status"
test ! -s "$ARTIFACTS/android-root.status"
test ! -s "$ARTIFACTS/android-network.status"
while IFS= read -r doc_path; do shasum -a 256 "$doc_path"; done \
  < "$ARTIFACTS/user-owned-documents.txt" \
  > "$ARTIFACTS/user-owned-documents.after.sha256"
cmp "$ARTIFACTS/user-owned-documents.before.sha256" "$ARTIFACTS/user-owned-documents.after.sha256"
```

Expected: both gitlink assertions and `cmp` exit 0; all nested/Android worktrees are clean. The iOS status artifact is reviewed only for the known user-owned/planning artifacts and must contain no uncommitted implementation path.

- [ ] **Generate exact four-repository review packages**

```bash
set -euo pipefail
cd /Users/leoqin/Developer/Mavio/mavio_ios
ARTIFACTS=.superpowers/sdd/runtime-remediation-artifacts/review-packages
git diff --binary c07695a75db5925a85db5ca12f75bfab4e1c0113...HEAD > "$ARTIFACTS/ios-root.diff"
git log --format='%H %s' c07695a75db5925a85db5ca12f75bfab4e1c0113..HEAD > "$ARTIFACTS/ios-root.commits"
git -C Packages/MavioNetwork diff --binary f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71...HEAD > "$ARTIFACTS/ios-package.diff"
git -C Packages/MavioNetwork log --format='%H %s' f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71..HEAD > "$ARTIFACTS/ios-package.commits"
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --binary 3df06eb34284edc5d7b960b012d6958cac7b67ba...HEAD > "$ARTIFACTS/android-root.diff"
git -C /Users/leoqin/Developer/Mavio/mavio_android log --format='%H %s' 3df06eb34284edc5d7b960b012d6958cac7b67ba..HEAD > "$ARTIFACTS/android-root.commits"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --binary a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8...HEAD > "$ARTIFACTS/android-network.diff"
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network log --format='%H %s' a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8..HEAD > "$ARTIFACTS/android-network.commits"
for path in \
  "$ARTIFACTS/ios-root.diff" \
  "$ARTIFACTS/ios-root.commits" \
  "$ARTIFACTS/ios-package.diff" \
  "$ARTIFACTS/ios-package.commits" \
  "$ARTIFACTS/android-root.diff" \
  "$ARTIFACTS/android-root.commits" \
  "$ARTIFACTS/android-network.diff" \
  "$ARTIFACTS/android-network.commits"; do
  test -s "$path"
done
git diff --check c07695a75db5925a85db5ca12f75bfab4e1c0113...HEAD
git -C Packages/MavioNetwork diff --check f792c97282daf7b9b5ac6a75ff3f0aacd9b23b71...HEAD
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check 3df06eb34284edc5d7b960b012d6958cac7b67ba...HEAD
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8...HEAD
```

Expected: eight non-missing review-package artifacts and four clean `diff --check` results.

- [ ] **Dispatch six independent final reviews**

Every reviewer receives the approved spec, five phase issues, all eight review-package artifacts, gate logs, status files, and checksum comparison. Write results to these exact paths:

| Review | Exact brief | Output |
| --- | --- | --- |
| Runtime | Verify every disposition and exclusion, exact public outcomes, and no unresolved P1/P2 runtime defect. | `.superpowers/sdd/runtime-remediation-artifacts/final-reviews/runtime.md` |
| Concurrency | Verify admission/commit linearization, barriers, close/drain completion, stale-context rejection, failure precedence, and absence of timing-only proof. | `.superpowers/sdd/runtime-remediation-artifacts/final-reviews/concurrency.md` |
| Transport | Verify throwable ownership, endpoint-level one-wire `421`, upload preflight/API-26 DEX evidence, owned/borrowed resource boundaries, and retry budgets. | `.superpowers/sdd/runtime-remediation-artifacts/final-reviews/transport.md` |
| Auth | Verify login begin/commit authorization, cancellation precedence, retired sign-out consume/checkpoint/fatal policy, and newer-session authority. | `.superpowers/sdd/runtime-remediation-artifacts/final-reviews/auth.md` |
| Parity | Compare iOS/Android matrices and fixture registrations; permit only native error/result shape differences approved by the spec. | `.superpowers/sdd/runtime-remediation-artifacts/final-reviews/parity.md` |
| Governance | Verify ledger `114`, `80`, `53/53`, `62/62/62`, exact mirrors, nested/parent commit protocol, explicit write sets, gate availability reporting, and 18 unchanged checksums. | `.superpowers/sdd/runtime-remediation-artifacts/final-reviews/governance.md` |

Each report must state reviewed SHAs, commands/artifacts inspected, findings by severity, and `CLEAN` only when no unresolved in-scope P1/P2 remains. Resolve findings through the same behavioral RED/GREEN/REFACTOR and repository review protocol; rerun affected integrated gates. Mark the five phase issues complete only after all six reports are clean.
