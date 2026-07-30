# Android P1 CI/Auth/Progress Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the Android P1 refresh-generation and CI validator self-bypass findings, plus the related Android upload progress wrapped fatal/cancellation P2.

**Architecture:** Keep fixes narrow and reuse existing framework primitives: `TokenRefreshFailureReportGate` for generation, hardened shell constants for workflow safety, and `fatalErrorOrNull` / `networkCancellationExceptionOrNull` for callback error classification. Each phase has a RED test before production/script changes.

**Tech Stack:** Kotlin, kotlinx.coroutines, Gradle/Jacoco, Bash, GitHub Actions YAML, Ruby/YAML shell probes.

---

### Task 1: Preserve Refresh Failure Generation Through Android Refresh Client

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] **Step 1: Write the failing test**

Add a test that creates a default `MavioAPIClient` with a refresh transport returning terminal unauthorized. During the refresh failure path, update the shared `UserCore` to a newer token before cleanup completes. Assert the newer token is preserved and `loginRequired()` is false.

- [ ] **Step 2: Run the failing test**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.refresh client failure preserves newer login generation' --rerun-tasks
```

Expected before implementation: the newer token is cleared or login-required becomes true.

- [ ] **Step 3: Implement the gate forwarding**

Make `CurrentTokenAuthSession` implement `AuthSessionRefreshFailureContextHandler` and forward `handleRefreshFailure(failureReportGate)` to the app coordinator. Keep no-arg fallback for callers without a gate.

- [ ] **Step 4: Run the targeted test**

Run the same targeted Gradle command. Expected: PASS.

### Task 2: Harden Android CI Validator Steps Against Shell Startup Bypass

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

- [ ] **Step 1: Add RED shell-env bypass tests**

Add tests proving validator steps with `env: BASH_ENV` fail. Add a test proving the ci-config lint job must run wrapper validation before validator scripts. Add a test proving Gradle probes in `validate-network-ci-config.sh` include `--dependency-verification strict`.

- [ ] **Step 2: Run validator tests and confirm failure**

Run:

```bash
bash Scripts/validate-gradle-dependency-verification-tests.sh
bash Scripts/validate-network-ci-config-tests.sh
```

Expected before implementation: new tests fail.

- [ ] **Step 3: Harden workflow and validators**

Apply the hardened shell to lint-job validator and wrapper steps. Extend validator logic to reject unsafe env on validator steps, require lint-job wrapper validation before validators, and require explicit strict dependency verification for internal Gradle probes.

- [ ] **Step 4: Run validator tests**

Run:

```bash
bash Scripts/validate-gradle-dependency-verification-tests.sh
bash Scripts/validate-network-ci-config-tests.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-network-ci-config.sh
```

Expected: PASS, except any existing dirty-tree guard only if intentionally triggered.

### Task 3: Preserve Fatal/Cancellation Semantics In Android Upload Progress

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Add RED progress tests**

Add tests for terminal upload completion progress and real request-body progress where callbacks throw `NetworkError.RequestFailed(fatal)` and `NetworkError.RequestFailed(CancellationException(...))`.

- [ ] **Step 2: Run targeted tests and confirm failure**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.upload completion progress wrapped fatal escapes' --tests 'com.mavio.network.NetworkPipelineTest.upload completion progress wrapped cancellation escapes' --tests 'com.mavio.network.OkHttpTransportTest.upload progress request body wrapped fatal escapes' --tests 'com.mavio.network.OkHttpTransportTest.upload progress request body wrapped cancellation escapes' --rerun-tasks
```

Expected before implementation: wrapped fatal/cancellation is swallowed.

- [ ] **Step 3: Implement callback error classification**

In both progress emitters, rethrow `fatalErrorOrNull()` and `networkCancellationExceptionOrNull()` before swallowing ordinary exceptions.

- [ ] **Step 4: Run targeted tests**

Run the same targeted Gradle command. Expected: PASS.

### Task 4: Regression And Review

**Files:**
- Review all modified files above.

- [ ] **Step 1: Run Android regression**

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon :mavio-network:test :mavio-app-networking:test :mavio-app-networking:requiredAppNetworkingTests
```

- [ ] **Step 2: Run validators**

```bash
bash Scripts/validate-gradle-dependency-verification-tests.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-network-ci-config-tests.sh
bash Scripts/validate-network-ci-config.sh
bash Scripts/validate-network-contract-fixture-mirror.sh
git diff --check
```

- [ ] **Step 3: Request subagent review**

Dispatch separate read-only reviewers for auth generation, CI validator hardening, and upload progress fatal/cancellation. Fix any P1/P2 they find before final reporting.

## Self-Review

- Spec coverage: all three selected high-priority findings have implementation and verification tasks.
- Placeholder scan: no TBD/TODO placeholders.
- Type consistency: plan uses existing `TokenRefreshFailureReportGate`, `AuthSessionRefreshFailureContextHandler`, `fatalErrorOrNull`, and `networkCancellationExceptionOrNull`.
