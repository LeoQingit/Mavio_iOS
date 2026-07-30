# Network Review Closeout Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest review findings that can cause auth lockups, missing logout transitions, CI false-greens, or upload replay regressions.

**Architecture:** Keep public API churn minimal. Fix trust and runtime behavior through existing validators, coordinator context, app-session state, and upload replay guards. Every production change is paired with a focused failing test before implementation.

**Tech Stack:** Swift/SwiftUI/XCTest, Kotlin/JUnit/kotlinx-coroutines, Bash/Ruby validators, GitHub Actions YAML.

---

### Task 1: Harden Android CI Checkout and JVM Environment Validation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`

- [ ] **Step 1: Write failing validator tests**

Add tests that synthesize a workflow with an extra `actions/checkout` before `Validate network CI configuration`; expected result is rejection. Add tests that assert hardened shell strings unset `JAVA_OPTS`, `JDK_JAVA_OPTIONS`, and `_JAVA_OPTIONS`.

- [ ] **Step 2: Run tests and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-network-ci-config-tests.sh
bash Scripts/validate-gradle-dependency-verification-tests.sh
```

Expected: new tests fail before implementation.

- [ ] **Step 3: Implement minimal validator hardening**

Reject any checkout in `android-network-unit` that is not the root checkout or canonical iOS fixture checkout. Update all hardened shell strings and isolated Gradle invocations to clear `JAVA_OPTS`, `JDK_JAVA_OPTIONS`, and `_JAVA_OPTIONS`.

- [ ] **Step 4: Verify GREEN**

Run the same two shell tests plus:

```bash
bash Scripts/validate-network-ci-config.sh
bash Scripts/validate-gradle-dependency-verification.sh
```

Expected: tests pass or stop only at an already-known dirty-tree guard.

### Task 2: Fix Android Auth Reentrant Close Drain

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [ ] **Step 1: Write failing reentrant tests**

Add a test where an external `closeAndDrain()` starts while a flight is in commit, then the commit hook calls `closeAndDrain()` again. Add the same shape for discard.

- [ ] **Step 2: Run focused tests and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest
```

Expected: new test fails by hanging or timing out before implementation.

- [ ] **Step 3: Implement current-flight skip while close is already pending**

When `closeAndDrain()` sees `closed=true`, check `CurrentFlightContext`. If present and the current flight is the reentrant flight being drained, mark cancellation requested and return without awaiting global `closeCompletion`.

- [ ] **Step 4: Narrow unbounded non-cancellable waits where feasible**

Keep final cleanup non-cancellable, but do not wrap arbitrary result awaits in a broad `NonCancellable` scope unless needed for state consistency.

- [ ] **Step 5: Verify GREEN**

Run the focused Gradle command again.

### Task 3: Wire Auth Invalidation Into App-Visible State

**Files:**
- Modify/Create: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/App/AppSessionViewState.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/App/ContentView.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] **Step 1: Write/enable failing iOS UI-state tests**

Use existing `NetworkWiringTests` expectations around `AppSessionViewState`. Ensure tests prove notification-driven and durable `loginRequired=true` states update UI-facing state.

- [ ] **Step 2: Implement minimal SwiftUI session state**

Create `AppSessionViewState` as a main-actor observable object that reads `UserCore.shared.loginRequired()` on startup and subscribes to `UserCore.loginRequiredNotification`. Wire `ContentView` to show a login-required view when true.

- [ ] **Step 3: Add Android production wiring test**

Prove `MavioAPIClient` passes a production `sessionInvalidationHandler` into `AppAuthSessionCoordinator`, or exposes a constructor hook that production can supply.

- [ ] **Step 4: Implement Android wiring**

Thread a minimal invalidation handler through `MavioAPIClient` without adding a heavy UI framework dependency.

- [ ] **Step 5: Verify focused tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --filter NetworkWiringTests
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests com.mavio.app.networking.MavioAPIClientTest
```

### Task 4: Remove Unusable Gemini File Replay and Make Snapshot Cleanup Active-Safe

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Write failing Gemini endpoint test**

Assert file-backed `GeminiUploadRequests.directFileUpload(uploadURL, filePath)` has `EndpointReplayPolicy.Automatic` or otherwise does not trigger upload-file replay snapshotting.

- [ ] **Step 2: Write failing old-active snapshot test**

Create a marked snapshot directory with old timestamps plus an active marker/lease, trigger another replay capture, and assert the active directory survives.

- [ ] **Step 3: Implement minimal behavior**

Remove explicit `ReplaySafe` from Gemini file-backed direct upload. Add an active-safe marker/lease rule to snapshot cleanup, or make cleanup delete only directories that have an inactive/abandoned marker.

- [ ] **Step 4: Verify focused tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests com.mavio.app.requests.GeminiUploadRequestsTest :mavio-network:test --tests com.mavio.network.NetworkPipelineTest
```

### Task 5: Close Test-Gate False Greens

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RuntimeContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Add failing iOS validator test for Perl env mutation**

Extend self-tests so `perl -e` writing `ENV["GITHUB_ENV"]` is rejected.

- [ ] **Step 2: Add production-facing Android connectivity assertion**

Expose or test the production OkHttp client setting so changing `.retryOnConnectionFailure(false)` fails a test.

- [ ] **Step 3: Ban generic real-time close stress timeouts**

Update source audit to reject `withTimeout(` in audited close stress tests and replace the existing real-time timeout with event-based coordination.

- [ ] **Step 4: Verify focused tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
/usr/bin/ruby --disable=gems Scripts/validate-network-ci-config.rb
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests com.mavio.network.RuntimeContractFixtureTest --tests com.mavio.network.NetworkPipelineTest --tests com.mavio.network.OkHttpTransportTest
```

### Task 6: Final Review and Scope Verification

**Files:** no new production files expected.

- [ ] **Step 1: Run diff hygiene**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
```

- [ ] **Step 2: Run focused suites from Tasks 1-5**

Run every focused command listed above.

- [ ] **Step 3: Dispatch final review agents**

Ask independent reviewers to check CI trust, auth lifecycle, upload replay, and test-gate quality. Fix any confirmed P1/P2 regressions.

- [ ] **Step 4: Confirm scope**

Verify no URL/host/path/baseURL input-defense change and no Gemini memory-backed hard cap.
