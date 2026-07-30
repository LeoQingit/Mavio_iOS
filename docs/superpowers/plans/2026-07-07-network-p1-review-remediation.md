# Network P1 Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the four confirmed P1 issues from the 2026-07-07 network review without expanding public API or touching deferred URL input-defense work.

**Architecture:** Each fix is a narrow vertical slice with a behavioral regression test or verifier. Runtime semantics stay inside existing Android/iOS network abstractions; CI and remote enforcement stay in scripts/workflows and GitHub branch protection.

**Tech Stack:** Kotlin/JUnit/coroutines for Android network tests, Bash/Ruby for iOS CI script validation, GitHub CLI/API for branch protection.

---

### Task 1: Android Reactive 401 Direct Refresh Failure

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [ ] **Step 1: Write the failing test**

Add a test beside `plain force refresh failure after 401 reports and throws unauthorized`:

```kotlin
@Test
fun `plain force refresh network failure after 401 propagates refresh failure`() = runTest {
    val refreshError = NetworkError.RequestFailed(TransientTransportException("refresh timed out"))
    val auth = PlainForceRefreshFailureAuthSession(
        currentToken = "current-token",
        refreshError = refreshError
    )
    val transport = ScriptedTransport(
        response(statusCode = 401, body = "expired".encodeToByteArray())
    )

    val error = assertFailsWith<NetworkError.RequestFailed> {
        client(transport = transport, authSession = auth).send(
            endpoint(auth = MavioAuthPolicy.Refreshable)
        )
    }

    assertTrue(error === refreshError)
    assertEquals("Bearer current-token", transport.requests.single().headers["Authorization"])
    assertEquals(0, auth.failureReports)
    assertEquals(
        listOf(AuthTokenRefreshPolicy.ReuseIfValid, AuthTokenRefreshPolicy.ForceRefresh),
        auth.policies
    )
}
```

- [ ] **Step 2: Run the specific test and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.plain force refresh network failure after 401 propagates refresh failure'
```

Expected before implementation: failure because `NetworkError.Unauthorized` is thrown.

- [ ] **Step 3: Implement minimal fix**

In `EndpointPipeline.kt`, in the `catch (error: Exception)` branch after reactive `ForceRefresh`, preserve cancellation, report only notifiable failures, and throw non-notifiable `NetworkError`s:

```kotlin
if (shouldNotifyRefreshFailure(error)) {
    session.handleRefreshFailureIfNeeded(null)
    AuthRetryDecision.TerminalUnauthorized
} else if (error is NetworkError) {
    throw error
} else {
    AuthRetryDecision.TerminalUnauthorized
}
```

- [ ] **Step 4: Run targeted and neighboring tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.plain force refresh network failure after 401 propagates refresh failure' --tests 'com.mavio.network.NetworkPipelineTest.plain force refresh failure after 401 reports and throws unauthorized' --tests 'com.mavio.network.NetworkPipelineTest.reactive force refresh fatal JVM error escapes without terminal unauthorized fallback'
```

Expected: all selected tests pass.

### Task 2: Android iOS Fixture Pin Reconciliation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh` if present, otherwise add shell assertions to the existing validator test path used by the repo.

- [ ] **Step 1: Write/extend validation test**

Add coverage that a canonical fixture directory missing `NetworkContractFixtures.sha256` or `auth-401-replay.json` fails validation.

- [ ] **Step 2: Verify RED**

Run the validator test command found in the Android repo. Expected: the new missing-fixture case fails before implementation.

- [ ] **Step 3: Implement minimal fix**

Update `ios-ref.txt` to:

```text
a578261b9536f1b262f8f64cd85ddf151c97ad80
```

Extend `validate-network-ci-config.sh` to fail if the canonical fixture directory configured by `mavio.networkContractFixtures` or the workflow checkout path does not contain `NetworkContractFixtures.sha256` and `auth-401-replay.json`.

- [ ] **Step 4: Run config validation**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-network-ci-config.sh
```

Expected: pass with the local current iOS fixture directory.

### Task 3: iOS Simulator Secret Cleanup Race

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] **Step 1: Write validator coverage**

Extend `validate-network-ci-config.rb` to assert that `run-real-backend-tests.sh` emits the `MAVIO_SIMULATOR_SECRET_CLEANUP simulator=... file=...` marker before the simulator-side `cat > "$path"` writes the verification code.

- [ ] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected before implementation: failure because marker emission happens after assignment returns.

- [ ] **Step 3: Implement minimal fix**

Make the simulator secret path deterministic in shell before writing:

```bash
SIMULATOR_VERIFICATION_CODE_FILE="/tmp/mavio-real-backend-verification-code-${$}.txt"
```

Emit the parent cleanup marker immediately after assigning the path and before `create_simulator_verification_code_file` writes the code. Update `create_simulator_verification_code_file` to use the already assigned path.

- [ ] **Step 4: Run validator**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected: pass.

### Task 4: Remote Branch Protection Enforcement

**Files:**
- Remote GitHub settings for `LeoQingit/Mavio_iOS/main`
- Remote GitHub settings for `LeoQingit/Mavio_Android/main`

- [ ] **Step 1: Configure iOS required checks**

Use GitHub branch protection or rulesets so `LeoQingit/Mavio_iOS/main` requires:

```text
Network CI config gate
iOS unit gate
iOS coverage artifacts
Android JVM unit gate
```

Do not require `Cross-platform real backend`.

- [ ] **Step 2: Configure Android required checks**

Use GitHub branch protection or rulesets so `LeoQingit/Mavio_Android/main` requires:

```text
android-network-unit
```

- [ ] **Step 3: Verify remote state**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash Scripts/verify-branch-protection.sh
```

Expected: `branch protection verified`.

### Task 5: Final Verification and Review

**Files:**
- No planned file modifications.

- [ ] **Step 1: Run targeted checks**

Run Android targeted tests, Android validator, iOS validator, and branch protection verifier.

- [ ] **Step 2: Dispatch multi-agent review**

Ask one reviewer to verify Android runtime behavior, one to verify Android/iOS CI parity pins, and one to verify iOS real-backend secret cleanup ordering.

- [ ] **Step 3: Commit changed repos**

Commit each changed Git repository separately with scoped messages after tests pass.
