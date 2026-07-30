# Network Review Follow-up Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the July 4 follow-up review findings without changing deferred URL/host/path/baseURL validation.

**Architecture:** Narrow unsafe public surfaces, add bounded secret readers and safe error stringification, and move CI sibling pins into source-controlled files. Keep endpoint-based network clients and shared contract fixtures as the behavioral source of truth.

**Tech Stack:** Swift Package/XCTest, Kotlin/JVM/JUnit, Bash/Ruby CI validators, Gradle.

---

### Task 1: Android Safe Error Stringification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkError.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ResponseDecoderTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Add failing tests**

Add tests asserting `NetworkError.DecodingFailed(IllegalStateException("token=secret")).toString()` and `NetworkError.RequestFailed(IOException("token=secret")).toString()` omit raw cause messages while reporting cause type/presence.

- [ ] **Step 2: Run targeted tests**

Run: `./gradlew --no-daemon test --tests '*ResponseDecoderTest*' --tests '*OkHttpTransportTest*'`

Expected: fail before implementation. If JDK is unavailable, record the blocker and run static checks.

- [ ] **Step 3: Implement safe `toString()` overrides**

Override `toString()` on wrapper errors to output safe metadata only.

- [ ] **Step 4: Verify**

Run the same targeted tests, then `git diff --check`.

### Task 2: Bounded Verification-Code File Readers

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-real-backend-test-support/src/main/kotlin/com/mavio/testsupport/RealBackendLifecycle.kt`

- [ ] **Step 1: Add failing validation tests**

Extend Ruby validator and smoke/unit tests to reject non-regular, empty, multiline, and oversized verification-code files.

- [ ] **Step 2: Implement bounded readers**

Use regular-file checks and small byte limits before reading. Output only path/presence metadata, never file content.

- [ ] **Step 3: Verify**

Run `ruby Scripts/validate-network-ci-config.rb`, Swift smoke tests, and Android unit tests if JDK is available.

### Task 3: iOS Raw Transport Surface Narrowing

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/MavioBackendAPITests.swift`

- [ ] **Step 1: Add failing surface tests**

Assert raw `data(for:responseBodyLimit:)` and `upload(for:body:responseBodyLimit:)` are not ordinary public production entry points.

- [ ] **Step 2: Narrow visibility**

Make raw transport methods internal or SPI while preserving internal pipeline use.

- [ ] **Step 3: Verify**

Run `swift test --package-path Packages/MavioNetwork`.

### Task 4: Bound Explicit Unlimited Response Collection

**Files:**
- Modify: iOS and Android response body limit/collector implementation and tests.

- [ ] **Step 1: Add hostile large-response tests**

Use real collector paths to prove explicit unlimited cannot retain unbounded data.

- [ ] **Step 2: Add hard ceiling or make unlimited internal**

Keep default 10 MiB behavior unchanged.

- [ ] **Step 3: Verify platform tests**

Run iOS package tests and Android collector tests when JDK is available.

### Task 5: Android Auth Refresh Internal Surface

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify relevant tests.

- [ ] **Step 1: Add source/API guard**

Test that refresh-loading and flight gate types are not broad public API.

- [ ] **Step 2: Apply `internal` visibility**

Preserve app integration paths that are currently required.

- [ ] **Step 3: Verify tests/compile**

Run Gradle compile/tests if JDK is available.

### Task 6: Source-Controlled Cross-Repo Pins

**Files:**
- Create source-controlled pin files in iOS and Android repos.
- Modify GitHub workflows and validators.

- [ ] **Step 1: Add validator failures**

CI config validation must fail if workflows use only mutable GitHub variables for sibling SHA pins.

- [ ] **Step 2: Add pin files and workflow usage**

Use committed SHA files as default source of truth.

- [ ] **Step 3: Verify validators**

Run iOS Ruby validator and Android shell validators.

### Task 7: Gradle Dependency Verification

**Files:**
- Modify Android Gradle config/verification scripts.

- [ ] **Step 1: Detect metadata requirement**

Validator fails if dependency verification metadata is absent.

- [ ] **Step 2: Add or generate metadata**

If current environment lacks JDK and cannot generate it, create an explicit blocked issue and leave validator in warning mode only if hard failure would block all local work.

- [ ] **Step 3: Verify wrapper/dependency validators**

Run Android validation scripts.

### Task 8: Clean Historical Local Logs

**Files:**
- Remove ignored local `.real-backend-test-logs` artifacts from workspace.

- [ ] **Step 1: Confirm ignored status**

Run `git check-ignore .real-backend-test-logs`.

- [ ] **Step 2: Delete local historical logs**

Remove only ignored local artifacts.

- [ ] **Step 3: Verify git status**

Ensure no tracked files were removed.

### Task 9: Final Multi-Agent Review

**Files:** none expected.

- [ ] **Step 1: Run local verification**

Run iOS tests and validators; run Android validators and Gradle if JDK exists.

- [ ] **Step 2: Dispatch read-only reviewers**

Review privacy, runtime, parity, CI, and API surface.

- [ ] **Step 3: Fix any confirmed blockers**

Use another TDD cycle for confirmed issues.
