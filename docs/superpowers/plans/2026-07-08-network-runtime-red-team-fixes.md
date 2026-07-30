# Network Runtime Red-Team Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the accepted July 8 runtime red-team findings without broadening public API or changing deferred URL/input-defense scope.

**Architecture:** Keep the existing Android upload replay guard and auth fallback model. Make snapshot cleanup conservative, align custom/plain auth tests with the fallback rule where old-token context exists, and harden iOS shell temp-dir cleanup locally in helper functions.

**Tech Stack:** Kotlin/JUnit/kotlinx-coroutines for Android, Bash/Ruby script validators for iOS, local markdown issue tracker.

---

### Task 1: Protect Active Android Upload Snapshots

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Write the failing test**

Add a test that creates a fresh marked snapshot directory, starts a replay-safe upload capture, and asserts the fresh marked directory still exists afterward.

- [ ] **Step 2: Run the focused test and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests com.mavio.network.NetworkPipelineTest
```

Expected: the new test fails on the current unconditional marked-directory deletion.

- [ ] **Step 3: Implement stale-only cleanup**

Change `cleanupOwnedSnapshots()` so it computes a cutoff of 24 hours and deletes only marked directories whose newest relevant timestamp is older than the cutoff. Preserve fresh marked directories.

- [ ] **Step 4: Verify GREEN**

Run the same focused Gradle command. Expected: PASS.

### Task 2: Align Android Auth Fallback Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [ ] **Step 1: Add/adjust failing behavior test**

Lock the intended behavior: unknown refresh failure with a current token sends the stale token and does not report immediately; terminal 401 after fallback reports exactly once.

- [ ] **Step 2: Run focused auth tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests com.mavio.network.NetworkPipelineTest
```

Expected: RED if an existing plain/custom path still asserts immediate report for old-token fallback.

- [ ] **Step 3: Implement minimal alignment only if RED exposes a production or supported integration gap**

Prefer existing `AuthSessionReuseRefreshFailure` fallback. Do not add a heavier auth state machine.

- [ ] **Step 4: Verify GREEN**

Run focused auth tests. Expected: PASS.

### Task 3: Harden iOS Gradle Helper Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Test/validate: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] **Step 1: Add a shell cleanup helper or validator assertion**

Make the cleanup observable through source validation or a small shell probe. The assertion must fail if a helper creates temp dirs without a cleanup trap.

- [ ] **Step 2: Run validator and verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" /usr/bin/ruby --disable=gems Scripts/validate-network-ci-config.rb
```

Expected: fails before helper cleanup is implemented, or reaches the existing dirty-tree guard after helper cleanup is already present.

- [ ] **Step 3: Implement cleanup in all three helpers**

Ensure temporary private `HOME` and `GRADLE_USER_HOME` are cleaned on success, failure, and interruption. Keep current Gradle env unsetting and wrapper invocation semantics.

- [ ] **Step 4: Verify scripts**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh Scripts/run-cross-platform-network-tests.sh
env -i HOME="$HOME" PATH="/usr/bin:/bin:/usr/sbin:/sbin" /usr/bin/ruby --disable=gems Scripts/validate-network-ci-config.rb
```

Expected: syntax passes; validator passes to the expected dirty-tree guard or fully passes in a clean checkout.

### Task 4: Final Verification

**Files:** no new production files expected.

- [ ] **Step 1: Run Android focused suite**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17 PATH=/opt/homebrew/opt/openjdk@17/bin:$PATH ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests com.mavio.network.NetworkPipelineTest
```

- [ ] **Step 2: Run script validation**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
```

- [ ] **Step 3: Review diff for scope**

Confirm no URL/host/path/baseURL input-defense changes and no Gemini memory-backed hard cap.
