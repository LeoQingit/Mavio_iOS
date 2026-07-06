# Network Review Remediation Round 3 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable P2/P3 findings from the latest multi-agent network review while keeping URL/host/path/baseURL input-defense work deferred.

**Architecture:** Use narrow TDD slices. Runtime changes stay inside existing coordinator/decoder/config boundaries. Release-gate behavior is enforced at entry points and validators. Documentation updates correct audit drift without changing public API decisions.

**Tech Stack:** Kotlin/JUnit/coroutines/Gradle, Swift/XCTest/SPM, Bash/Ruby CI validators, local markdown issue tracker.

---

### Task 1: Preserve Android Auth Refresh Fatal Errors After Last-Waiter Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`

- [x] **Step 1: Add failing regression test**

Add a test that starts a coordinated refresh, cancels the only waiter, then makes the refresh operation throw `FatalTestError("fatal after waiter cancel")`. Assert the waiter still observes cancellation, and `coordinator.closeAndDrain()` rethrows the same fatal error.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.fatal refresh error after last waiter cancellation is rethrown by drain'
```

Expected before implementation: fail because drain completes without rethrowing the fatal error.

- [x] **Step 2: Implement fatal preservation**

Make `TokenRefreshFlight.cancelAndDrain()` cancel the task and then observe task/result completion. If the flight task completed with a fatal `Error`, rethrow it. Keep ordinary waiter cancellation behavior unchanged.

Implemented with coordinator-level unobserved fatal storage, `NonCancellable` recording from waiter-cancellation cleanup, and coroutine-context based current-flight detection for reentrant `closeAndDrain()` during commit/discard cleanup.

- [x] **Step 3: Run focused coordinator tests**

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest'
```

Expected: all coordinator tests pass.

### Task 2: Require Explicit Real-Backend Base URL In Release Gate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleReporterTest.kt` or adjacent real-backend config tests

- [x] **Step 1: Add shell validator behavior probe**

Extend the Ruby validator to run `Scripts/run-cross-platform-network-tests.sh` with `MAVIO_RELEASE_GATE=1`, no explicit base URL, and local fallback verification code. Assert non-zero exit and an explicit error.

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected before implementation: fail.

- [x] **Step 2: Add Swift smoke configuration test**

Add a test proving `SmokeConfiguration.load(environment:)` rejects release-gate mode without `MAVIO_TEST_BASE_URL` or `MAVIO_REAL_BACKEND_BASE_URL`, while non-release mode still uses the local fallback default.

Run:

```bash
swift test --package-path Tools/MavioBackendSmoke --filter DisposableAccountTests/testSmokeConfigurationReleaseGateRequiresExplicitBaseURL
```

Expected before implementation: fail.

- [x] **Step 3: Add Android real-backend config test**

Add a test proving `RealBackendConfiguration.fromEnvironment` rejects release-gate mode without explicit base URL and preserves local fallback outside release-gate mode.

Run the focused test in the module that owns the real-backend support tests.

- [x] **Step 4: Implement base URL release-gate checks**

Add a shared rule in each entry point:

```text
if MAVIO_RELEASE_GATE=1 and both MAVIO_TEST_BASE_URL/MAVIO_REAL_BACKEND_BASE_URL are blank, fail before test execution.
```

Keep the existing default backend only for local non-release runs.

- [x] **Step 5: Run validators and focused tests**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
swift test --package-path Tools/MavioBackendSmoke
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*RealBackend*'
```

Expected: all pass.

### Task 3: Align Android Direct Decoder Wrapped Cancellation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/ResponseDecoder.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ResponseDecoderTest.kt`

- [x] **Step 1: Add failing direct decoder tests**

Add tests where `ResponseDecoder.custom` throws `NetworkError.RequestFailed(CancellationException("cancelled"))` and `NetworkError.DecodingFailed(CancellationException("cancelled"))`. Assert `decode` throws `CancellationException`.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.ResponseDecoderTest'
```

Expected before implementation: fail with wrapped `NetworkError`.

- [x] **Step 2: Implement cancellation unwrapping**

In `ResponseDecoder.decode`, when catching `NetworkError`, call the existing network-cancellation classifier and throw a `CancellationException` for cancellation cases. Preserve all non-cancellation `NetworkError` behavior.

- [x] **Step 3: Run decoder and pipeline tests**

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.ResponseDecoderTest' --tests 'com.mavio.network.NetworkPipelineTest.decoder fatal JVM error escapes without decoding failure wrapping'
```

Expected: all pass.

### Task 4: Reconcile P3 Documentation And Test-Quality Drift

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-final-review-phase-8-final-verification.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-06-network-review-phase-9-final-verification.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/2026-06-30-multi-agent-strict-review.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/MavioNetworkWiringNotes.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/MavioNetworkRequestArchitecture.mmd`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-architecture/01-endpoint-definition.mmd`
- Modify tests only if a narrow source-shape cleanup is directly supported by behavior tests.

- [x] **Step 1: Fix stale pin wording**

Change old final-verification records from present-tense pin wording to "historical value at that phase"; point to `docs/network-review/README.md` and pin files as current source of truth.

- [x] **Step 2: Mark strict-review action list historical**

Add a note before the 2026-06-30 recommended action list explaining it is preserved as review history and was later closed, accepted, or deferred.

- [x] **Step 3: Fix debug proxy public API wording**

Update `MavioNetworkWiringNotes.md` so it does not instruct public callers to pass a delegate through a non-public package API.

- [x] **Step 4: Add `timeoutProfile` to architecture diagrams**

Update Mermaid labels for `UploadOptions` to include `timeoutProfile`.

- [x] **Step 5: Run documentation checks**

Run:

```bash
rg -n "currently targets|Current iOS -> Android pin|Current Android -> iOS pin|UploadOptions: progressCallbackQueue, expectedFileSize<br/>|expectedFileSize\\\"]:::component" \
  docs/superpowers/issues/2026-07-05-final-review-phase-8-final-verification.md \
  docs/superpowers/issues/2026-07-06-network-review-phase-9-final-verification.md \
  docs/network-review/2026-06-30-multi-agent-strict-review.md \
  docs/MavioNetworkWiringNotes.md \
  docs/MavioNetworkRequestArchitecture.mmd \
  docs/network-architecture/01-endpoint-definition.mmd
```

Expected: no misleading current-pin wording remains; diagrams mention `timeoutProfile`.

### Task 5: Final Verification, Review, And Pin Refresh

**Files:**
- Update issue checkboxes and this plan.
- Update cross-repo pins once after substantive commits.

- [ ] **Step 1: Run final local gates**

Run:

```bash
swift test --package-path Packages/MavioNetwork
swift test --package-path Tools/MavioBackendSmoke
ruby Scripts/validate-network-ci-config.rb
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: all pass.

- [ ] **Step 2: Dispatch read-only multi-agent review**

Review runtime, CI, parity, docs, and security/privacy. Expected: no unresolved P0/P1/P2 in implemented scope.

- [ ] **Step 3: Commit and refresh pins**

Commit submodule changes first, then parent repos. Refresh iOS `android-ref.txt` to the latest substantive Android parent commit and Android `ios-ref.txt` to the latest substantive iOS parent commit. Do not recursively chase pin-only commits.
