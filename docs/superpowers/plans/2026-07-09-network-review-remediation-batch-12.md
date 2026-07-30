# Network Review Remediation Batch 12 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest P1/P2 review findings with targeted tests and no auth policy drift.

**Architecture:** Keep public APIs stable. Harden CI with source-controlled validators, add runtime guards at ownership boundaries, and use platform-local tests to pin parity-sensitive behavior.

**Tech Stack:** Swift/XCTest/SwiftPM, Kotlin/JUnit/Gradle, Bash/Ruby validators, GitHub Actions YAML.

---

### Task 1: CI Trust Root And Workflow Command Assertions

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [ ] Add failing validator tests for fixture/CODEOWNERS and `.gitmodules` trust-root coverage.
- [ ] Add failing validator tests proving comments/unrelated strings cannot satisfy `:mavio-app-networking:check`.
- [ ] Update CODEOWNERS and required path arrays.
- [ ] Replace raw grep/include checks with parsed workflow run-step assertions.
- [ ] Run iOS and Android validator tests.

### Task 2: iOS Runtime Safety

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppAuthSessionCoordinator.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] Add failing upload replay test where stale cleanup must not remove an active snapshot.
- [ ] Add active snapshot lease tracking and release it from snapshot cleanup.
- [ ] Add failing cancellation test around missing-token failure reporting.
- [ ] Move cancellation checks before session mutation in missing-token paths.
- [ ] Run targeted SwiftPM and xcodebuild tests.

### Task 3: Android Runtime Safety

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] Add failing 401 body-limit test proving login-required still happens.
- [ ] Add failing test proving cleanup failures are suppressed on body-limit terminal errors.
- [ ] Reorder terminal unauthorized handling to report auth failure before body-limit enforcement and preserve suppressed cleanup failures.
- [ ] Add failing invalidation handler suspension/cancellation test.
- [ ] Move external invalidation callback outside `NonCancellable` cleanup.
- [ ] Run targeted Gradle tests.

### Task 4: Android JVM ABI Hiding

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] Run `javap`/Java compile probe to identify production-visible testing hooks.
- [ ] Add `@JvmSynthetic` to testing-only Kotlin APIs that must remain available to Kotlin tests.
- [ ] Add or update a test/guard proving Java callers cannot compile against those hooks.
- [ ] Run app-networking targeted tests.

### Task 5: Review And Verification

**Files:**
- All modified files in this batch.

- [ ] Run targeted iOS/Android tests from Tasks 1-4.
- [ ] Run required Gradle smoke tasks affected by changed required test lists.
- [ ] Dispatch read-only review agents for CI, iOS runtime, Android runtime, and API surface.
- [ ] Fix review findings or record explicit deferrals.
