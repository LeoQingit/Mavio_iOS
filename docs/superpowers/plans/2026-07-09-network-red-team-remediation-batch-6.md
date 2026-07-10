# Network Red-Team Remediation Batch 6 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest CI trust, local gate, and fixture parity gaps without changing deferred runtime-security scope.

**Architecture:** Source-controlled trust roots are enforced by validators and CODEOWNERS. Local release evidence gets a strict mode. Shared fixtures keep helper-level checks but gain representative pipeline-level tests. Missing-token behavior is documented as app-layer login-required plus core-layer invalid-request.

**Tech Stack:** Bash, Ruby, GitHub Actions metadata, Swift/XCTest, Kotlin/JUnit/Gradle, local markdown issue tracker.

---

### Task 1: Android Gitlink Trust Root

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/CODEOWNERS`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`

- [x] Add a failing validator probe where `mavio-network` lacks an owner but child paths are covered.
- [x] Add `mavio-network` to Android CODEOWNERS and required validator paths.
- [x] Run `bash Scripts/validate-network-ci-config-tests.sh`.

### Task 2: Branch Protection Docs And Local Strict Evidence

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [x] Update docs so Android required checks include `android-network-ci-configuration` and `android-network-unit`.
- [x] Add strict local evidence mode that rejects single-platform skip in unit and coverage scripts.
- [x] Add strict local coverage mode that rejects coverage threshold/pattern overrides.
- [x] Add validator self-probes for strict-mode behavior.
- [x] Run `ruby -c Scripts/validate-network-ci-config.rb` and focused validator probes.

### Task 3: Retry HTTP Status Pipeline Coverage

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RetryHTTPStatusContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RetryHttpStatusContractFixtureTest.kt`

- [x] Add one iOS pipeline-level retry assertion for the shared `automatic-get-429-retry-after-delta` case.
- [x] Add one Android pipeline-level retry assertion for the same semantic case.
- [x] Keep helper-level fixture checks intact.
- [x] Run focused Swift and Gradle tests.

### Task 4: Missing-Token Contract Layering

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/Auth401ReplayContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/Auth401ReplayContractFixtureTest.kt`

- [x] Clarify docs: app adapters convert protected missing current token into login-required invalidation; core pipeline missing bearer token remains invalid request.
- [x] Add/keep explicit core fixture/test assertion that missing token is invalid request so the layer boundary is locked.
- [x] Run focused missing-token/auth fixture tests.

### Task 5: Final Verification And Review

- [x] Run `git diff --check` in iOS root, iOS package, Android root, and Android `mavio-network`.
- [x] Run all focused validators/tests from Tasks 1-4.
- [x] Dispatch final subagent review for CI/fixture parity changes.
- [x] Fix confirmed findings or record HITL blockers.

Verification notes:
- `bash Scripts/validate-network-ci-config-tests.sh` passed in Android root.
- `swift test --package-path Packages/MavioNetwork --filter 'RetryHTTPStatusContractFixtureTests|Auth401ReplayContractFixtureTests|ContractFixtureLoaderTests'` passed.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17 ./gradlew --no-daemon --dependency-verification strict :test --tests 'com.mavio.network.RetryHttpStatusContractFixtureTest' --tests 'com.mavio.network.Auth401ReplayContractFixtureTest' --tests 'com.mavio.network.ContractFixtureLoaderTest'` passed in Android `mavio-network`.
- `git diff --check` passed in iOS root, iOS package, Android root, and Android `mavio-network`.
- Final subagent reviews found no P1/P2/P3 blockers.
- Remote GitHub branch-protection/CODEOWNERS enforcement remains HITL repository configuration.
