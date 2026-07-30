# Network Review Round 4 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix actionable non-deferred findings from the latest network review across iOS and Android.

**Architecture:** Implement narrow TDD slices that preserve existing APIs where possible. Release-gate behavior fails closed, iOS app-owned sessions use the existing core ownership enum, standalone Android network checks get an explicit strict mode, upload progress contract coverage is made production-path aware, and docs/issue metadata are reconciled after runtime fixes.

**Tech Stack:** Swift/XCTest/SPM, Bash/Ruby CI validators, Kotlin/JUnit/Gradle/OkHttp, local markdown issue tracker, shared network contract fixtures.

---

## Explicit Exclusions

Do not fix these in this plan:

- `UploadURLValidator` double-encoded control-character path checks.
- `UploadURLValidator` explicit non-443 port rejection.
- Any other URL, host, path, or base URL input-defense hardening.

## Task 1: Real-Backend Release-Gate Secret And Log Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RealBackendLifecycleReporterTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/RealBackendInstrumentedTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`

- [x] **Step 1: Add failing iOS validator probes**

Extend `assert_release_gate_runner_requires_explicit_base_url` or add adjacent probes in `Scripts/validate-network-ci-config.rb`:

```ruby
def assert_release_gate_runner_rejects_default_verification_code(path)
  env = {
    "MAVIO_RELEASE_GATE" => "1",
    "MAVIO_TEST_BASE_URL" => "https://release-gate.example.test",
    "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE" => "1",
    "MAVIO_SKIP_IOS" => "1",
    "MAVIO_SKIP_ANDROID" => "0",
    "MAVIO_SKIP_DEVICE_TESTS" => "0"
  }
  stdout, stderr, status = Open3.capture3(
    env,
    "env",
    "-u", "MAVIO_TEST_VERIFICATION_CODE",
    "-u", "MAVIO_REAL_BACKEND_VERIFICATION_CODE",
    "-u", "MAVIO_TEST_VERIFICATION_CODE_FILE",
    "-u", "MAVIO_REAL_BACKEND_VERIFICATION_CODE_FILE",
    "bash",
    File.join(ROOT, path)
  )
  combined = "#{stdout}\n#{stderr}"
  assert(!status.success?, "#{path} accepted release-gate default verification code fallback")
  assert(combined.include?("MAVIO_RELEASE_GATE=1 requires an explicit verification code"),
         "#{path} did not report release-gate verification-code rejection")
end
```

Add a logcat redaction behavior probe that extracts `redact_stream`, feeds a simulated logcat line containing a Bearer token and email, and asserts the sentinel values are absent.

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
```

Expected before implementation: fail.

- [x] **Step 2: Add failing Swift smoke configuration test**

Add a test in `DisposableAccountTests`:

```swift
func testSmokeConfigurationReleaseGateRejectsDefaultVerificationCodeFallback() throws {
    XCTAssertThrowsError(
        try SmokeConfiguration.load(environment: [
            "MAVIO_RELEASE_GATE": "1",
            "MAVIO_TEST_BASE_URL": "https://release-gate.example.test",
            "MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE": "1"
        ])
    ) { error in
        XCTAssertTrue(String(describing: error).contains("MAVIO_RELEASE_GATE=1 requires an explicit verification code"))
    }
}
```

Run:

```bash
swift test --package-path Tools/MavioBackendSmoke --filter DisposableAccountTests/testSmokeConfigurationReleaseGateRejectsDefaultVerificationCodeFallback
```

Expected before implementation: fail.

- [x] **Step 3: Add failing Android configuration tests**

Add tests to `RealBackendLifecycleReporterTest` proving `RealBackendConfiguration.fromEnvironment` rejects release-gate default fallback and still accepts fallback outside release-gate.

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.RealBackendLifecycleReporterTest'
```

Expected before implementation: fail.

- [x] **Step 4: Implement release-gate explicit verification-code requirement**

In each loader/runner, before accepting `MAVIO_ALLOW_DEFAULT_TEST_VERIFICATION_CODE=1`, check release-gate mode. If `MAVIO_RELEASE_GATE=1`, throw/fail with:

```text
MAVIO_RELEASE_GATE=1 requires an explicit verification code.
```

Keep default fallback for local non-release runs.

- [x] **Step 5: Redact Android logcat diagnostics**

Route `adb logcat` output through redaction before writing:

```bash
run_with_timeout "$ANDROID_ADB_OPERATION_TIMEOUT_SECONDS" "$ADB" logcat -d -t 300 2>&1 \
  | redact_stream >"$LOG_DIR/${prefix}_logcat.log" || true
```

Extend `redact_stream` to redact Bearer tokens and email-like values:

```bash
sed -E \
  -e 's/(Bearer )[A-Za-z0-9._~+\/=-]+/\1<redacted>/g' \
  -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/<redacted-email>/g'
```

- [x] **Step 6: Run focused validation**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
swift test --package-path Tools/MavioBackendSmoke
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*RealBackend*'
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: all pass.

## Task 2: iOS App-Owned Session Ownership

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [x] **Step 1: Add failing app-owned close test**

Add a test that creates app dependencies without injecting a `ManagedURLSession`, builds a client, calls `close()`, and asserts the created owner invalidates. Use an invalidation-recording delegate/session pattern already present in `NetworkWiringTests`.

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppFactoryClientCloseInvalidatesAppCreatedManagedSession CODE_SIGNING_ALLOWED=NO
```

Expected before implementation: fail.

- [x] **Step 2: Add borrowed-session regression test**

Add a test that injects a caller-supplied `ManagedURLSession`, builds a client, calls `close()`, and asserts the injected session is not invalidated by close.

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppFactoryClientCloseDoesNotInvalidateBorrowedManagedSession CODE_SIGNING_ALLOWED=NO
```

Expected: pass after implementation and fail if borrowed semantics regress.

- [x] **Step 3: Implement ownership propagation**

Add ownership state to `MavioAPIClient.Dependencies`:

```swift
let managedSessionOwnership: NetworkClientSessionOwnership
```

Set `.owned` when `managedSession == nil` and `.borrowed` when caller injects a session. Pass it to both the refresh client and app client initializers:

```swift
managedSession: dependencies.managedSession,
sessionOwnership: dependencies.managedSessionOwnership
```

- [x] **Step 4: Run iOS focused tests**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: all pass.

## Task 3: Standalone Android `mavio-network` Strict Test-Support Gate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`

- [x] **Step 1: Add failing strict-mode probe**

Extend Android `Scripts/validate-network-ci-config.sh` to run standalone `mavio-network` with a strict env and a temporarily missing sibling path probe, or add a direct source assertion that `build.gradle.kts` fails when `MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT=1` and `hasRealBackendTestSupport` is false.

Expected before implementation: validator fails because no fail-closed rule exists.

- [x] **Step 2: Implement strict-mode fail closed**

In standalone `mavio-network/build.gradle.kts`, add:

```kotlin
val requireRealBackendTestSupport = providers.environmentVariable("MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT")
    .map { it == "1" }
    .orElse(false)

if (!hasRealBackendTestSupport && requireRealBackendTestSupport.get()) {
    throw GradleException("MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT=1 requires sibling :mavio-real-backend-test-support.")
}
```

Keep local non-strict warn/exclude behavior.

- [x] **Step 3: Wire validator probe**

Ensure the parent Android validator proves the standalone strict-mode expression exists and, when practical, executes:

```bash
MAVIO_REQUIRE_REAL_BACKEND_TEST_SUPPORT=1 ./gradlew --no-daemon -p mavio-network tasks --quiet
```

from a context where the sibling is not included or by using a copied temp checkout.

- [x] **Step 4: Run focused validation**

Run:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*RealBackend*'
```

Expected: all pass.

## Task 4: Upload Progress Initial-Zero Production Coverage

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/URLSessionNetworkSession.swift` or adjacent upload transport file if the production path lacks an initial emission hook.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift` if fixture expectations need comments or helpers.

- [x] **Step 1: Add failing production-path iOS upload progress test**

Add a test that exercises the real iOS upload-progress transport path, not the fake contract session, and asserts observed progress starts with `0.0` before intermediate values.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadWithProgressStartsAtZero
```

Expected before implementation: fail if iOS does not emit initial zero.

- [x] **Step 2: Implement preferred contract**

If the test fails, emit `0.0` at the start of the iOS upload path before registering/starting the upload task. Preserve cancellation behavior: cancelled or failed uploads must not emit final `1.0` unless the request succeeds.

- [x] **Step 3: Run upload progress contracts**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testURLSessionUploadWithProgressStartsAtZero|RuntimeContractFixtureTests/testUploadProgressMatchesSharedFixtures|RuntimeContractFixtureTests/testUploadProgressClampFixtureMatchesProductionReporter'
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.RuntimeContractFixtureTest'
```

Expected: all pass.

## Task 5: Review Docs And Issue Tracker Metadata

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`
- Modify: completed issue files under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

- [x] **Step 1: Fix owned-session README drift**

Move iOS `NetworkClient` owned-session API from Intentional Deferrals to completed/resolved state. Keep app-level shared teardown caveat if still applicable.

- [x] **Step 2: Normalize completed issue status**

Add `Status: complete` to completed post-review and round2 phase files that lack it. Normalize `Status: completed` to `Status: complete`.

- [x] **Step 3: Normalize labels**

Replace `Label: done` with `Label: complete`. Replace `Label: backlog-hitl` with a documented active label such as `Label: ready-for-human`, preserving blocked/HITL text in the issue body.

- [x] **Step 4: Document pin policy**

Add a short note to `docs/network-review/README.md` that docs-only and pin-only commits are not recursively chased unless they affect fixtures, runtime behavior, or CI enforcement.

- [x] **Step 5: Run metadata scans**

Run:

```bash
rg -n "Status: completed|Label: done|Label: backlog-hitl|NetworkClient.*owned-session public API changes" docs/superpowers/issues docs/network-review/README.md
```

Expected: no stale metadata or deferred owned-session wording remains.

## Task 6: Final Verification, Multi-Agent Review, And Pins

**Files:**
- Update issue and plan status.
- Refresh cross-repo pins once after substantive commits.

- [x] **Step 1: Run final gates**

Run:

```bash
swift test --package-path Packages/MavioNetwork
swift test --package-path Tools/MavioBackendSmoke
ruby Scripts/validate-network-ci-config.rb
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: all pass.

- [x] **Step 2: Dispatch read-only multi-agent review**

Review runtime, CI, parity, docs, and security/privacy. Expected: no unresolved P0/P1/P2 in implemented scope.

- [x] **Step 3: Refresh pins and commit**

Commit submodule changes first, then Android parent, then iOS parent. Refresh iOS `android-ref.txt` to the latest substantive Android parent commit and Android `ios-ref.txt` to the latest substantive iOS parent commit. Do not recursively chase docs-only or pin-only commits.
