# Network P1 Gate And Parity Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Close three confirmed P1 findings in CI gates and auth-session parity without reopening deferred URL input-defense work.

**Architecture:** Keep changes inside existing script validators and auth-session internals. Use fail-first regression probes for CI gates and public behavior tests for auth close semantics.

**Tech Stack:** Bash, Ruby/YAML, Swift/XCTest, Kotlin/JUnit where Android parity tests are needed.

---

### Task 1: iOS Critical App Coverage Gate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [x] **Step 1: Add failing validator probes**

Add Ruby self-tests that construct minimal `xccov` JSON and verify:

```ruby
assert_ios_app_critical_coverage_guard_behavior
```

The probe must fail when `Mavio/Networking/` is absent, when matched files have zero executable lines, and when matched coverage is below threshold.

- [x] **Step 2: Run validator to confirm RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected before implementation: failure because the critical coverage guard does not exist.

- [x] **Step 3: Implement coverage guard**

Add `IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT` and `IOS_APP_CRITICAL_COVERAGE_PATTERNS`, then extend `enforce_ios_app_coverage_threshold` or add a sibling helper that parses `files` under the `Mavio.app` target and enforces the critical patterns.

- [x] **Step 4: Run focused verification**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
bash -n Scripts/run-network-coverage.sh
```

Expected: both pass.

### Task 2: Gradle Strict Invocation Argv Validation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [x] **Step 1: Add failing Android validator probe**

Add a fixture where the real Gradle invocation omits strict verification and the same line appends `; echo "--dependency-verification strict"`.

- [x] **Step 2: Add failing iOS validator probe**

Add an equivalent Ruby self-test that proves `./gradlew --no-daemon :mavio-network:check :mavio-app-networking:check; echo "--dependency-verification strict"` is rejected.

- [x] **Step 3: Run validators to confirm RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-gradle-dependency-verification-tests.sh
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected before implementation: at least one new spoofing probe fails.

- [x] **Step 4: Implement argv extraction**

Update both validators so the accepted command is truncated at `;`, `&&`, or `||` before checking required Gradle args. Reject piped Gradle commands and failure masking as today.

- [x] **Step 5: Run focused verification**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-gradle-dependency-verification-tests.sh
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected: both pass.

### Task 3: Auth Session Close Error Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Auth/AuthSessionCoordinating.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/CoordinatedAuthSessionTests.swift`
- Optional inspect: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`

- [x] **Step 1: Update iOS failing tests**

Change closed-session tests to expect `CancellationError` from `accessToken(policy:)` and `currentAccessTokenContext()`.

- [x] **Step 2: Run focused iOS test to confirm RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests
```

Expected before implementation: failure because iOS throws `NetworkError.invalidRequest`.

- [x] **Step 3: Implement cancellation semantics**

Change `CoordinatedAuthSessionCloseState.ensureOpen()` to throw `CancellationError()` when closed.

- [x] **Step 4: Run focused verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter CoordinatedAuthSessionTests
swift test --package-path Packages/MavioNetwork --filter TokenRefreshCoordinatorTests
```

Expected: both pass.

### Task 4: Final Review And Verification

- [x] Run all focused validators and tests from Tasks 1-3.
- [x] Run `git diff --check` in iOS root, iOS network package, Android root, and Android network package.
- [x] Dispatch read-only subagent review for CI gate robustness and auth close parity.
- [x] Fix any confirmed P1/P0 or direct regression found by review.

## Execution Notes

- Focused validators and tests passed.
- Android root `Scripts/validate-network-ci-config.sh` was also invoked with Android Studio JBR. It failed by design because the working tree contains the uncommitted Android validator changes from this plan, and that script's dependency-artifact drift gate rejects modified network files until they are committed.
