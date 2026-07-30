# Network P1 Rereview Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the confirmed follow-up P0/P1 findings from the July 7 multi-agent network rereview.

**Architecture:** Runtime fixes are narrow semantic alignments with deterministic tests. Gate fixes add fail-closed validators and avoid treating manual real-backend jobs as PR-required checks. Android/iOS cross-repo source control is reconciled only after all code fixes pass.

**Tech Stack:** Swift/XCTest/SwiftPM, Kotlin/JUnit/Gradle/Jacoco, Ruby/Bash CI validators, GitHub CLI for branch protection inspection.

---

## File Structure

- iOS auth runtime: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`, `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`, `Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`.
- Android upload timeout parity: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkSessionConfiguration.kt`, `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`, `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`.
- Android coverage fail-closed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`, `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/GradleSmokeTest.kt`.
- CI/branch protection/real-backend gates: `.github/workflows/network-real-backend.yml`, `.github/workflows/network-unit.yml`, `Scripts/verify-branch-protection.sh`, `Scripts/validate-network-ci-config.rb`, `Scripts/run-real-backend-tests.sh`, `Scripts/run-cross-platform-network-tests.sh`, `MavioTests/RealBackendLifecycleTests.swift`, Android real-backend Gradle/build files.
- Cross-repo pin: `.github/network-ci/android-ref.txt` after Android commits exist.

---

### Task 1: Fix iOS nil refreshID commit behavior

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify if needed: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`

- [ ] **Step 1: Reproduce the current failure**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests/testCoordinatedAuthSessionStagesRefreshAndCommitsOnce
```

Expected before fix: FAIL with `TokenRefreshFlightError(... CancellationError ...)`.

- [ ] **Step 2: Add or strengthen nil-refreshID test coverage**

Ensure the test proves `AuthSessionRefreshResult(accessToken:)` commits exactly once with the default nil refresh ID:

```swift
XCTAssertEqual(loader.commitCount, 1)
XCTAssertEqual(loader.discardCount, 0)
```

- [ ] **Step 3: Implement minimal nil-refreshID authorization behavior**

Adjust the iOS coordinated close/commit gate so nil refresh IDs are accepted while the session is open. Non-nil refresh IDs must continue through the existing ID-backed authorization path.

- [ ] **Step 4: Add non-nil regression coverage**

Add a focused test proving non-nil `refreshID` still requires authorization and still commits when authorized.

- [ ] **Step 5: Verify**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests
```

Expected: PASS.

### Task 2: Align Android upload readTimeout profiles

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkSessionConfiguration.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Write failing timeout assertions**

Add tests that capture the effective OkHttp client for upload calls and assert:

```kotlin
assertEquals(120_000, client.readTimeoutMillis)
assertEquals(120_000, client.writeTimeoutMillis)
assertEquals(600_000, client.callTimeoutMillis)
```

for `UploadOptimized`, and:

```kotlin
assertEquals(300_000, client.readTimeoutMillis)
assertEquals(300_000, client.writeTimeoutMillis)
assertEquals(3_600_000, client.callTimeoutMillis)
```

for `LargeFileUploadOptimized`.

- [ ] **Step 2: Run RED**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.*upload*timeout*'
```

Expected before fix: read timeout assertions fail at 60_000.

- [ ] **Step 3: Implement profile values and application**

Set upload profile read timeouts in `NetworkSessionConfiguration.kt`, and apply `builder.readTimeout(...)` in `OkHttpNetworkTransport.newCall` when an upload profile is present.

- [ ] **Step 4: Run GREEN**

Run the same Gradle command. Expected: PASS.

### Task 3: Make Android critical coverage target presence fail closed

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/GradleSmokeTest.kt`

- [ ] **Step 1: Add failing smoke expectations**

Extend `GradleSmokeTest` to require a task named `verifyCriticalNetworkCoverageTargets` and require `tasks.check` to depend on it.

- [ ] **Step 2: Run RED**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.GradleSmokeTest.*coverage*'
```

Expected before fix: FAIL because the task is missing.

- [ ] **Step 3: Add verification task**

Create a Gradle task that checks compiled class directories or JaCoCo XML for each expected critical target pattern. It must throw `GradleException("Missing critical coverage target(s): ...")` when any expected target has zero matches.

- [ ] **Step 4: Wire into check**

Make `check` depend on both `jacocoTestCoverageVerification` and `verifyCriticalNetworkCoverageTargets`.

- [ ] **Step 5: Verify**

Run:

```bash
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test :mavio-network:jacocoTestReport :mavio-network:verifyCriticalNetworkCoverageTargets :mavio-network:jacocoTestCoverageVerification
```

Expected: PASS.

### Task 4: Fix branch-protection required-context semantics

**Files:**
- Modify: `Scripts/verify-branch-protection.sh`
- Modify: `Scripts/validate-network-ci-config.rb`
- Modify if needed: `docs/network-review/README.md`

- [ ] **Step 1: Update expected required contexts**

Remove manual real-backend workflow from PR-required contexts. Keep automatic network CI config/unit/coverage contexts.

- [ ] **Step 2: Add validator assertion**

Assert no `workflow_dispatch`-only job is listed as a PR-required branch-protection context.

- [ ] **Step 3: Run validator**

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: PASS.

- [ ] **Step 4: Verify remote state still fails until GitHub is configured**

```bash
bash Scripts/verify-branch-protection.sh
```

Expected until human config: FAIL clearly with missing branch protection, not with a misleading real-backend required-context mismatch.

### Task 5: Split real-backend config gates from opt-in lifecycle tests

**Files:**
- Modify: `MavioTests/RealBackendLifecycleTests.swift`
- Create or modify: `MavioTests/RealBackendConfigurationTests.swift`
- Modify: Android real-backend Gradle/scripts as needed.
- Modify: `Scripts/validate-network-ci-config.rb`

- [ ] **Step 1: Move iOS pure configuration negative tests**

Move release-gate, verification-code, and cleartext/base-url configuration tests into a test class that does not call `XCTSkip` when `MAVIO_RUN_REAL_BACKEND_TESTS != 1`.

- [ ] **Step 2: Keep real network lifecycle opt-in**

Leave only true external-service lifecycle tests behind the real-backend env gate.

- [ ] **Step 3: Add Android release-gate fail-closed path**

Ensure `MAVIO_RELEASE_GATE=1` or explicit real-backend gate selection fails if support modules, env, or execution signals are missing.

- [ ] **Step 4: Verify focused gates**

Run the iOS configuration tests without real-backend env and expect execution, not skip. Run Android validator and expect fail-closed checks to pass.

### Task 6: Reconcile Android commits and iOS android-ref pin

**Files:**
- Modify: `.github/network-ci/android-ref.txt`
- Modify: `Scripts/validate-network-ci-config.rb`
- Android repositories: `/Users/leoqin/Developer/Mavio/mavio_android` and `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

- [ ] **Step 1: Commit Android submodule after all Android tests pass**

Commit `mavio-network` changes with a focused message.

- [ ] **Step 2: Commit Android root gitlink and root changes**

Commit Android root changes after submodule commit exists.

- [ ] **Step 3: Update iOS android-ref**

Write the Android root commit SHA to `.github/network-ci/android-ref.txt`.

- [ ] **Step 4: Add local drift warning/fail mode**

Enhance validator so a local sibling checkout that is dirty or diverges from `android-ref.txt` is reported clearly in review mode.

- [ ] **Step 5: Verify**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: PASS when pin and local state are reconciled.

### Task 7: Record Gemini memory-backed hard-cap accepted risk

**Files:**
- Modify or create issue under `docs/superpowers/issues/`

- [ ] **Step 1: Record accepted risk**

Create a `wontfix` or accepted-risk issue noting that no Gemini memory-backed hard cap is added in this batch.

- [ ] **Step 2: Verify docs/tests still state small-payload policy**

Run the existing iOS and Android focused documentation tests.

---

## Final Verification

Run after all tasks:

```bash
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests
ruby Scripts/validate-network-ci-config.rb
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test :mavio-network:jacocoTestReport :mavio-network:verifyCriticalNetworkCoverageTargets :mavio-network:jacocoTestCoverageVerification
```

Then run multi-agent review over the final dirty tree before commit/pin reconciliation.
