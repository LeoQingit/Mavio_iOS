# Network Review Remediation Batch 14 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest CI trust, Android ABI/runtime, fixture parity, debug profile, and iOS auth lifecycle review findings.

**Architecture:** Preserve current public behavior except where explicitly hardening internal surfaces. CI trust parsing moves from exact-line grep to CODEOWNERS effective-owner evaluation. Runtime fixes preserve primary errors and encode intended lifecycle semantics in tests.

**Tech Stack:** Bash/Ruby validators, Kotlin/JVM with Gradle/JUnit, Swift/XCTest/SwiftPM.

---

### Task 1: CODEOWNERS Effective-Owner Verification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/verify-branch-protection.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/verify-branch-protection-tests.sh`

- [ ] Add failing probe where remote `main` contains a trusted required rule followed by a later untrusted broader override.
- [ ] Replace exact-line grep with last-match-wins CODEOWNERS parsing.
- [ ] Run both verifier probe scripts.

### Task 2: Android Network ABI Containment

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`

- [ ] Add reflection tests for Java-visible auth internals.
- [ ] Hide `TokenRefreshCommitAuthorization.from`, coordinator-injection constructors, and gate-taking refresh failure hooks from Java.
- [ ] Run targeted `SourceContractAuditTest` and `:mavio-network:check`.

### Task 3: Fixture Parity Assertions

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RuntimeContractFixtureTest.kt`

- [ ] Update iOS auth fixture count from 10 to 12.
- [ ] Assert `iOS resource timeout == Android call timeout` for each upload timeout fixture case.
- [ ] Add non-empty assertions for the auth fixture loops where cheap.
- [ ] Run targeted iOS SwiftPM tests and Android runtime fixture tests.

### Task 4: Android Proactive Refresh Cleanup Error Preservation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: Android tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/`

- [ ] Add failing test for proactive refresh auth failure plus throwing cleanup/handler.
- [ ] Preserve the primary refresh failure and suppress cleanup failures.
- [ ] Run targeted network auth/proactive refresh tests.

### Task 5: Android Debug Artifact and Factory Guard

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

- [ ] Make `makeTestingClient` Kotlin-internal/test-only.
- [ ] Extend debug profile guard to `jar`, `assemble`, and `classes`.
- [ ] Add reflection/source tests and dry-run guard checks.

### Task 6: iOS Auth Lifecycle Gate Coverage

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] Extend close-window tests to assert durable login-required/notification semantics.
- [ ] Add newer auth lifecycle tests to required-test runner maps.
- [ ] Update validator required-test probes.
- [ ] Run targeted XCTest where local toolchain allows.
