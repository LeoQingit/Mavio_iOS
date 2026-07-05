# Network Rereview Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the 2026-07-05 multi-agent rereview findings while keeping URL/host/path/baseURL runtime validation deferred.

**Architecture:** Split the work into six independently reviewable slices: iOS session lifecycle, real-backend cleanup/release-gate semantics, Android upload replay/close semantics, shared fixture coverage, CI coverage/signal hardening, and API/docs issue reconciliation. Runtime fixes use TDD; CI/script fixes use shell/Ruby validator probes; documentation fixes use grep/source-audit checks.

**Tech Stack:** SwiftPM/XCTest, Bash/Ruby CI validators, Kotlin/JVM, OkHttp, Gradle/Jacoco, shared JSON contract fixtures, local markdown issue tracker.

---

### Task 1: iOS Managed URLSession Finish Lifecycle

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`

- [ ] **Step 1: Write the failing test**

In `NetworkPipelineTests.swift`, replace the current `testManagedURLSessionDeinitCancelsAfterOnlyFinishTasksAndInvalidate` expectation with:

```swift
@available(macOS, deprecated: 10.15)
func testManagedURLSessionDeinitDoesNotCancelAfterFinishTasksAndInvalidate() {
    let urlSession = RecordingURLSession()

    autoreleasepool {
        var sessionOwner: ManagedURLSession? = ManagedURLSession(urlSession: urlSession)
        sessionOwner?.finishTasksAndInvalidate()
        sessionOwner = nil
    }

    XCTAssertEqual(urlSession.finishTasksAndInvalidateCallCount, 1)
    XCTAssertEqual(urlSession.invalidateAndCancelCallCount, 0)
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testManagedURLSessionDeinitDoesNotCancelAfterFinishTasksAndInvalidate
```

Expected: FAIL because current `deinit` calls `invalidateAndCancel()`.

- [ ] **Step 3: Implement minimal lifecycle fix**

In `ManagedURLSession`, change `deinit` to avoid cancelling a finishing session:

```swift
deinit {
    invalidateAndCancelIfActive()
}
```

Add this helper next to `invalidateAndCancelIfNeeded()`:

```swift
private func invalidateAndCancelIfActive() {
    invalidationLock.withLock {
        guard invalidationState == .active else {
            return
        }

        invalidationState = .cancelled
        urlSession.invalidateAndCancel()
    }
}
```

Keep `public func invalidateAndCancel()` using `invalidateAndCancelIfNeeded()` so explicit cancel after finish still cancels.

- [ ] **Step 4: Verify GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testManagedURLSession(DeinitDoesNotCancelAfterFinishTasksAndInvalidate|ExplicitCancelAfterFinishCanCancel)'
```

Expected: PASS.

- [ ] **Step 5: Commit iOS network submodule**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
git add Sources/MavioNetwork/Session/NetworkSession.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "fix: preserve managed urlsession finish semantics"
```

---

### Task 2: Real-Backend Parent Cleanup And Release Gate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`

- [ ] **Step 1: Add RED validator probes for parent cleanup ownership**

In `validate-network-ci-config.rb`, extend `assert_cross_platform_real_backend_secret_handoff` or add `assert_cross_platform_parent_secret_cleanup`. The probe must assert the runner contains all of these strings:

```ruby
assert(runner.include?("register_ios_simulator_secret_cleanup"),
       "run-cross-platform-network-tests.sh parent must register iOS simulator secret cleanup")
assert(runner.include?("register_android_device_secret_cleanup"),
       "run-cross-platform-network-tests.sh parent must register Android device secret cleanup")
assert(runner.include?("cleanup_registered_ios_simulator_secrets"),
       "run-cross-platform-network-tests.sh parent cleanup must unset simulator secret env")
assert(runner.include?("cleanup_registered_android_device_secrets"),
       "run-cross-platform-network-tests.sh parent cleanup must remove Android device secret files")
```

- [ ] **Step 2: Add RED validator for release-gate skip rejection**

In `validate-network-ci-config.rb`, update the real-backend workflow assertions so the workflow either has no `run_device_tests` input or maps it to a failure-only non-release path. The minimal chosen policy is no skip input:

```ruby
assert(!real_triggers.fetch("workflow_dispatch").fetch("inputs", {}).key?("run_device_tests"),
       "network-real-backend.yml must not expose a release-gate input that skips device phases")
assert(!real_backend_workflow_body.include?("MAVIO_SKIP_DEVICE_TESTS:"),
       "network-real-backend.yml must not set MAVIO_SKIP_DEVICE_TESTS for the release gate")
```

- [ ] **Step 3: Verify RED**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: FAIL on missing parent cleanup registration and release-gate skip removal.

- [ ] **Step 4: Implement parent cleanup registry**

In `run-cross-platform-network-tests.sh`, add arrays and cleanup functions before `cleanup_cross_platform_environment()`:

```bash
registered_ios_simulator_ids=()
registered_ios_simulator_secret_files=()
registered_android_device_secret_files=()

register_ios_simulator_secret_cleanup() {
  registered_ios_simulator_ids+=("$1")
  registered_ios_simulator_secret_files+=("$2")
}

register_android_device_secret_cleanup() {
  registered_android_device_secret_files+=("$1")
}

cleanup_registered_ios_simulator_secrets() {
  local index simulator_id secret_file
  for index in "${!registered_ios_simulator_ids[@]}"; do
    simulator_id="${registered_ios_simulator_ids[$index]}"
    secret_file="${registered_ios_simulator_secret_files[$index]}"
    run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_RUN_REAL_BACKEND_TESTS >/dev/null 2>&1 || true
    run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_REAL_BACKEND_BASE_URL >/dev/null 2>&1 || true
    run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" xcrun simctl spawn "$simulator_id" launchctl unsetenv MAVIO_TEST_VERIFICATION_CODE_FILE >/dev/null 2>&1 || true
    run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" xcrun simctl spawn "$simulator_id" rm -f "$secret_file" >/dev/null 2>&1 || true
  done
}

cleanup_registered_android_device_secrets() {
  local secret_file
  for secret_file in "${registered_android_device_secret_files[@]}"; do
    run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" "$ADB" shell run-as com.mavio.androidtest rm -f "${secret_file#/data/data/com.mavio.androidtest/}" >/dev/null 2>&1 || true
  done
}
```

Call both cleanup functions at the start of `cleanup_cross_platform_environment()`, after `cleanup_timeout_temp_files`.

Register the Android device secret immediately after this assignment:

```bash
device_secret_file="/data/data/com.mavio.androidtest/files/mavio-real-backend-verification-code.txt"
```

```bash
register_android_device_secret_cleanup "$device_secret_file"
```

For iOS app XCTest, make `run-real-backend-tests.sh` print a machine-readable cleanup line after creating `SIMULATOR_VERIFICATION_CODE_FILE`:

```bash
printf "MAVIO_SIMULATOR_SECRET_CLEANUP simulator=%s file=%s\n" "$simulator_id" "$SIMULATOR_VERIFICATION_CODE_FILE" >&2
```

Then have `run_phase()` parse child logs after failure/timeout and call `register_ios_simulator_secret_cleanup` for that line.

- [ ] **Step 5: Remove release-gate skip input**

In `.github/workflows/network-real-backend.yml`, remove the `run_device_tests` input and remove the `MAVIO_SKIP_DEVICE_TESTS` env line. Device phases must run unless platform-level skip envs are set outside this workflow.

- [ ] **Step 6: Add post-registration cleanup behavior**

In `Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`, change `cleanupAfterFailure()` guard from:

```swift
guard verifiedDisposableAccount else {
    return
}
```

to:

```swift
guard cleanupToken != nil || verifiedDisposableAccount else {
    return
}
```

Keep `deleteVerifiedDisposableAccount(acceptedUsernames: cleanupUsernames)` as the deletion guard so cleanup remains constrained to generated disposable identifiers.

In `MavioTests/RealBackendLifecycleTests.swift`, change the catch cleanup branch so `cleanupToken != nil` attempts deletion with the same accepted account checks rather than immediately reporting skipped cleanup.

- [ ] **Step 7: Verify GREEN**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
swift test --package-path Tools/MavioBackendSmoke
git diff --check
```

Expected: validator and smoke-tool tests pass.

- [ ] **Step 8: Commit iOS parent**

```bash
git add .github/workflows/network-real-backend.yml Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh Scripts/validate-network-ci-config.rb Tools/MavioBackendSmoke MavioTests/RealBackendLifecycleTests.swift
git commit -m "fix: harden real backend cleanup gates"
```

---

### Task 3: Android Upload Replay And Close Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

- [ ] **Step 1: Write RED upload mutation test**

Add this `OkHttpTransportTest`. It uses a temp file and MockWebServer dispatcher that mutates the file after the first failed attempt; the second request must never send the mutated body.

```kotlin
@Test
fun `replay safe upload file rejects mutation between attempts`() = runTest {
    val uploadFile = kotlin.io.path.createTempFile("mavio-upload-replay", ".bin")
    java.nio.file.Files.writeString(uploadFile, "first")
    val server = MockWebServer()
    var requestCount = 0
    server.dispatcher = object : Dispatcher() {
        override fun dispatch(request: RecordedRequest): MockResponse {
            requestCount += 1
            if (requestCount == 1) {
                java.nio.file.Files.writeString(uploadFile, "second")
                return MockResponse().setResponseCode(503)
            }

            return MockResponse().setResponseCode(200).setBody("""{"ok":true}""")
        }
    }
    server.start()
    try {
        val transport = OkHttpNetworkTransport()
        val request = PreparedRequest(
            method = HTTPMethod.POST,
            uri = URI(server.url("/upload").toString()),
            headers = emptyMap(),
            task = NetworkTask.UploadFile(uploadFile.toString()),
            responseDecoder = ResponseDecoder.Json,
            retryPolicy = TransportRetryPolicy.Automatic,
            replayPolicy = EndpointReplayPolicy.ReplaySafe,
            responseBodyLimit = ResponseBodyLimit.Default
        )

        val error = assertFailsWith<NetworkError.RequestFailed> {
            transport.execute(request)
        }

        assertTrue(error.cause?.message.orEmpty().contains("Upload file changed"))
        assertEquals(1, requestCount)
    } finally {
        server.shutdown()
        java.nio.file.Files.deleteIfExists(uploadFile)
    }
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.replay safe upload file rejects mutation between attempts'
```

Expected: FAIL because current transport reopens path and can send changed content.

- [ ] **Step 3: Implement stable-file guard**

In `OkHttpNetworkTransport.kt`, capture file metadata before first attempt for `NetworkTask.UploadFile`: normalized path, size, and modified time. Before each retry attempt, revalidate that metadata. If changed, throw `NetworkError.RequestFailed(IOException("Upload file changed before replay"))`.

Keep the implementation local to upload-file execution; do not add public API.

- [ ] **Step 4: Add closeAndDrain contract test/documentation**

If deterministic transport quiescence cannot be implemented without broad OkHttp rewiring, update `android-network-contract.md` with:

```markdown
`NetworkClient.closeAndDrain()` drains owned auth sessions. Transport ownership close cancels active calls and closes owned OkHttp resources; it does not promise callback-level quiescence after cancellation.
```

Add a source audit in `NetworkPipelineTest` that checks this sentence exists and that `NetworkClient.closeAndDrain()` still invokes `drainableAuth.closeAndDrain()`.

- [ ] **Step 5: Verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --rerun-tasks --dependency-verification strict :mavio-network:check
```

Expected: BUILD SUCCESSFUL.

- [ ] **Step 6: Commit Android network submodule and Android parent docs**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git add src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git commit -m "fix: guard replayed upload files"
```

Then update and commit the Android parent docs/submodule pointer:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add docs/android-network-contract.md mavio-network
git commit -m "docs: clarify android network close semantics"
```

---

### Task 4: Shared Contract Fixture Coverage

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/redirect-policy.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/upload-progress.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RedirectPolicyContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RedirectPolicyContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RuntimeContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures/*`

- [ ] **Step 1: Add RED fixture cases**

Add a redirect case:

```json
{
  "name": "multi-hop-redirect-platform-cap-documented",
  "chainLength": 6,
  "expectedPlatformDifference": true,
  "ios": { "explicitMavioNetworkCap": false },
  "android": { "maxRedirectCount": 5 }
}
```

Add an upload progress case:

```json
{
  "name": "transport-terminal-before-decode-is-not-observable",
  "transportEvents": [0.25, 1.0],
  "decodeSucceeded": false,
  "expectedObservableProgress": [0.25, 0.9999999999999999]
}
```

- [ ] **Step 2: Verify RED**

Run iOS and Android fixture tests. Expected: FAIL because tests do not yet consume the new fields.

```bash
swift test --package-path Packages/MavioNetwork --filter 'RedirectPolicyContractFixtureTests|RuntimeContractFixtureTests'
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon :mavio-network:test --tests '*RedirectPolicyContractFixtureTest*' --tests '*RuntimeContractFixtureTest*'
```

- [ ] **Step 3: Update fixture tests**

Update iOS and Android fixture tests to parse `chainLength`, `expectedPlatformDifference`, `transportEvents`, and `expectedObservableProgress`. Tests must assert the documented platform difference rather than pretending redirect hop count is identical.

- [ ] **Step 4: Mirror fixtures into Android resources**

Copy updated fixtures to Android bundled resources and regenerate `NetworkContractFixtures.sha256`.

- [ ] **Step 5: Verify GREEN**

Run the same fixture test commands, then:

```bash
git diff --check
```

- [ ] **Step 6: Commit every touched repository shown by `git status --short`**

Use separate commits for canonical fixtures, iOS package test changes, and Android bundled fixture mirror if they live in different repos.

---

### Task 5: CI Coverage And Signal Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Add or modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/GradleSmokeTest.kt`

- [ ] **Step 1: Add RED CI validator assertions**

In `validate-network-ci-config.rb`, assert `ios-unit`, `ios-coverage`, and `android-unit` jobs have `needs: ci-config`.

Also assert coverage runner invokes app-networking coverage verification, for example `:mavio-app-networking:jacocoTestCoverageVerification`.

- [ ] **Step 2: Verify RED**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected: FAIL.

- [ ] **Step 3: Wire workflow dependencies**

Add `needs: ci-config` to iOS `network-unit.yml` platform jobs.

- [ ] **Step 4: Add Android app-networking Jacoco gate**

In `mavio-app-networking/build.gradle.kts`, add `jacoco`, `jacocoTestReport`, and `jacocoTestCoverageVerification` with a realistic threshold based on current coverage. Start with a package/module line threshold that current tests can pass. Add `check.dependsOn(jacocoTestCoverageVerification)`.

- [ ] **Step 5: Update coverage runner**

In `run-network-coverage.sh`, change Android coverage command to include:

```bash
:mavio-app-networking:jacocoTestReport :mavio-app-networking:jacocoTestCoverageVerification
```

- [ ] **Step 6: Verify GREEN**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --rerun-tasks --dependency-verification strict :mavio-app-networking:check
```

Expected: validator passes and Gradle build succeeds.

- [ ] **Step 7: Commit touched parent repos**

Commit iOS CI script/workflow changes in iOS parent and Android build changes in Android parent.

---

### Task 6: API Documentation And Issue Reconciliation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/*.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/superpowers/issues/*.md`

- [ ] **Step 1: Add RED source audits**

Add or extend Android tests so they fail until docs/source cover:

```kotlin
assertTrue(contract.contains("AuthSessionRefreshLoading"))
assertTrue(contract.contains("supported advanced integration API"))
assertTrue(contract.contains("makeTestingClient"))
assertTrue(contract.contains("supported test/debug API"))
assertTrue(contract.contains("TransientTransportException"))
```

- [ ] **Step 2: Verify RED**

Run focused Android tests:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon :mavio-network:test --tests '*SourceContractAuditTest*' :mavio-app-networking:test --tests '*MavioAPIClientTest*'
```

Expected: FAIL on missing documentation/audit strings.

- [ ] **Step 3: Update docs and audits**

Update `android-network-contract.md` to classify:

- `AuthSessionRefreshLoading` and `CoordinatedAuthSession` refresh-loading methods as supported advanced integration API.
- `makeTestingClient(...)` as supported test/debug API.
- `TransientTransportException` as supported integration/test hook.

Update source audit tests to lock those decisions.

- [ ] **Step 4: Reconcile issue tracker drift**

Use `rg` to find:

```bash
rg -n "c8d5be442b9|57e948e|0985db8|MAVIO_ANDROID_REF|Label: ready-for-agent|Status: ready-for-review" docs/superpowers/issues
```

For each active stale item, either update to current status or mark superseded. Do not modify URL/baseURL deferral into runtime work.

For Android issue files missing `Status:`, add `Status: superseded`, `Status: complete`, or `Status: ready-for-human` based on their body. If uncertain, use `Status: needs-triage` rather than guessing completion.

- [ ] **Step 5: Verify GREEN**

Run:

```bash
rg -n "c8d5be442b9|57e948e|0985db8|MAVIO_ANDROID_REF" docs/superpowers/issues || true
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon :mavio-network:test --tests '*SourceContractAuditTest*' :mavio-app-networking:test --tests '*MavioAPIClientTest*'
```

- [ ] **Step 6: Commit docs/tests**

Commit Android docs/tests in the relevant Android repos, then commit iOS issue reconciliation in iOS parent.

---

### Final Verification

- [ ] Run full iOS package tests:

```bash
swift test --package-path Packages/MavioNetwork
```

- [ ] Run iOS CI validator:

```bash
ruby Scripts/validate-network-ci-config.rb
```

- [ ] Run Android strict tests:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --rerun-tasks --dependency-verification strict :mavio-network:check :mavio-app-networking:check
```

- [ ] Run Android validators:

```bash
bash Scripts/validate-network-ci-config.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-gradle-dependency-verification-tests.sh
```

- [ ] Run final multi-agent read-only review focused on runtime lifecycle, real-backend cleanup, parity fixture coverage, CI false-green risk, and API docs.

- [ ] Confirm all four repos are clean:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios status --short
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
```
