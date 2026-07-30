# Network Runtime Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest runtime-review findings without changing the iOS auth fallback state machine.

**Architecture:** Android auth fallback is aligned to the current iOS behavior through narrow pipeline and app-session changes. CI trust, Gemini finalize retry, and replay snapshot cleanup are independent vertical slices with behavior tests.

**Tech Stack:** Kotlin, Swift reference semantics, Gradle, Bash/Ruby workflow validators, JUnit, kotlinx-coroutines-test.

---

### Task 1: Android auth fallback parity and refresh-client snapshot

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Write failing tests for unknown proactive refresh failure with fallback token: success path must send old token and not report refresh failure; fallback 401 path must report exactly once.
- [ ] Write failing app-session test proving refresh-client current token context binds the failure gate to the same generation as the returned token snapshot.
- [ ] Add an atomic token-plus-generation snapshot API to `UserSessionStore` and `UserCore`.
- [ ] Use the atomic snapshot in `currentAccessTokenContextForRefreshClient()`.
- [ ] Change Android proactive `TokenRefreshFlightError` refresh-stage handling so non-network unknown errors with no fallback token still notify, but fallback-token paths defer notification.
- [ ] Run the focused app-networking and network tests.

### Task 2: Android CI Gradle home hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [ ] Write failing validator tests for workflow steps that write `$HOME/.gradle/init.d` or set an unsafe `GRADLE_USER_HOME`.
- [ ] Set final Gradle test step `GRADLE_USER_HOME` to `${{ runner.temp }}/gradle-user-home`.
- [ ] Reject persistent Gradle init.d mutation and unsafe Gradle home overrides in both validators.
- [ ] Run validator test scripts.

### Task 3: Gemini finalize retry policy

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`

- [ ] Write failing endpoint tests asserting data-backed and file-backed direct `upload, finalize` endpoints use `EndpointTransportRetryPolicy.Disabled`.
- [ ] Set `transportRetryPolicy = EndpointTransportRetryPolicy.Disabled` in `makeDirectFileUpload`.
- [ ] Run the Gemini upload request tests.

### Task 4: Android upload replay snapshot cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Write failing test creating a fresh marked old snapshot directory and proving the next replay-safe upload deletes it.
- [ ] Keep the existing unmarked caller directory preservation test passing.
- [ ] Replace stale-age-only cleanup before capture with marked-owned cleanup before capture.
- [ ] Run focused network pipeline tests.

### Task 5: Integrated verification

**Files:**
- Verify only.

- [ ] Run `JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check`.
- [ ] Run `bash Scripts/validate-gradle-dependency-verification.sh`.
- [ ] Run `bash Scripts/validate-gradle-dependency-verification-tests.sh`.
- [ ] Run `bash Scripts/validate-network-ci-config-tests.sh`.
- [ ] Run `git diff --check` in Android root and `mavio-network`.
