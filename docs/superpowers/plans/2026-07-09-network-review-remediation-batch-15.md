# Network Review Remediation Batch 15 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the accepted auth, CI trust, fixture, logout, upload-progress, and issue-metadata findings from the latest multi-agent review.

**Architecture:** Keep fixes narrow and behavior-first. Auth final revalidation remains app-layer and symmetric across iOS/Android; CI proof moves from stdout text to exact machine evidence (`swift test list` plus anchored single-test execution); fixture schema checks fail closed without changing runtime networking APIs.

**Tech Stack:** Swift/XCTest/SwiftPM, Bash/Ruby CI validators, Kotlin/JUnit in the Android sibling repository, local markdown issue tracker.

---

### Task 1: iOS Refreshed Auth Final Revalidation

**Files:**
- Modify: `Mavio/Networking/AppAuthSessionCoordinator.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [x] Add failing XCTest coverage for `.forceRefresh` returning after `UserCore.setLoginVC()`.
- [x] Add failing XCTest coverage for `.forceRefresh` returning after a newer local login.
- [x] Reuse the existing final snapshot logic for `.refreshed` contexts.
- [x] Run the two targeted `NetworkWiringTests`.

### Task 2: Android Refreshable Auth Final Revalidation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [x] Add failing tests mirroring the iOS refreshable current-token revalidation cases.
- [x] Revalidate refreshable `accessTokenContext(policy)` before returning.
- [x] Run targeted Android app-networking tests.

### Task 3: SwiftPM Required-Test Machine Evidence

**Files:**
- Modify: `Scripts/run-network-unit-tests.sh`
- Modify: `Scripts/validate-network-ci-config.rb`

- [x] Add validator probes proving stdout-spoofed required-test logs fail.
- [x] Prove each required SwiftPM test exists with `swift test list`, then execute an anchored exact filter.
- [x] Reject zero-test execution and require exactly one successful test per required filter.
- [x] Add auth replay and fixture manifest/hash tests to required filters.
- [x] Run shell syntax and Ruby validator checks.

### Task 4: Strict Fixture Schema

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoader.swift`
- Modify/Test: fixture loader or contract fixture tests under `Packages/MavioNetwork/Tests/MavioNetworkTests`

- [x] Add failing tests proving unknown envelope and case keys are rejected.
- [x] Add strict key audit support for fixture case types.
- [x] Run targeted SwiftPM fixture tests.

### Task 5: High-Level Sign-Out Clears Local Session

**Files:**
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [x] Add failing tests for high-level sign-out clearing local token and requiring login.
- [x] Add a stale refresh commit race test around sign-out.
- [x] Implement `MavioAPIClient.signOut()` as a high-level app API.
- [x] Run targeted app network wiring tests.

### Task 6: File Upload Progress Fallback

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests`

- [x] Add regression test for file-backed upload expected size from `FileManager` attributes.
- [x] Parse `.size` as `NSNumber` or `Int64`.
- [x] Run targeted SwiftPM upload progress tests.

### Task 7: Issue Metadata Cleanup

**Files:**
- Modify: affected `docs/superpowers/issues/*.md`
- Optionally modify: `Scripts/validate-network-ci-config.rb`

- [x] Normalize non-canonical `Status: done` to `Status: complete`.
- [x] Add top-level `Status:` to active issue files found by review.
- [x] Run a local metadata check for missing and non-canonical statuses.

### Task 8: Review And Verification

**Files:**
- All changed files.

- [x] Run targeted iOS, SwiftPM, Ruby/shell, and Android tests that are available locally.
- [x] Dispatch subagent review for auth parity and CI/test-trust changes.
- [x] Fix review findings or record explicit deferrals.

### Task 9: Subagent Review Follow-Up

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoader.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`
- Modify: `docs/superpowers/issues/*.md`

- [x] Restore Android close-through-authorized-refresh-commit behavior while keeping direct current-token reads closed.
- [x] Add Android refresh-client close-after-token-snapshot guard.
- [x] Add Android generation-gated app login commit API and stale-commit regression tests.
- [x] Extend fixture schema validation to nested objects/object arrays.
- [x] Normalize remaining non-canonical `Status: accepted` values.
