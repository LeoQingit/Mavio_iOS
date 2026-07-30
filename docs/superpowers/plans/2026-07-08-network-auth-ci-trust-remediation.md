# Network Auth and CI Trust Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close confirmed auth runtime and CI trust findings from the latest multi-agent review without expanding URL/input-defense scope.

**Architecture:** Keep changes inside existing auth, CI validator, and test gate modules. Prefer behavior tests over source substring tests. Do not add public API.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit, Bash/Ruby workflow validators, Gradle.

---

## File Map

- `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`: make terminal auth failure reporting cancellation-resilient.
- `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`: update/add iOS auth cancellation reporting tests.
- `Scripts/run-network-unit-tests.sh`: add iOS login-required tests to required XCTest execution guard.
- `Scripts/run-network-coverage.sh`: add same iOS login-required tests to coverage execution guard.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`: reject job-level `continue-on-error`.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`: add negative test.
- `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`: fix canonical iOS repo and sparse checkout manifest.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`: assert fixed canonical repo and sparse checkout manifest.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`: include every failure generation during pending clear coalescing.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`: synchronize refresh client box.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`: add concurrent null-gate generation test.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`: add production auth behavior test.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`: require exact auth behavior tests.

### Task 1: iOS Terminal Auth Failure Reporting

- [ ] Write or update a failing XCTest showing a self-cancelled unauthorized refresh still reports one auth failure.
- [ ] Run the targeted Swift test and confirm it fails under current code.
- [ ] Remove the pre-report cancellation skip from terminal failure reporting while keeping real cancellation failures unreported.
- [ ] Run the targeted auth tests and confirm they pass.
- [ ] Add newly relevant login-required XCTest names to both required execution guards.

### Task 2: Android CI Trust

- [ ] Add a failing shell validator test for job-level `continue-on-error`.
- [ ] Add failing validator coverage for mutable canonical iOS repository identity and missing `NetworkContractFixtures.sha256` sparse checkout.
- [ ] Update the Gradle dependency-verification validator to reject job-level `continue-on-error`.
- [ ] Update Android network workflow to fixed iOS repo identity and sparse checkout manifest.
- [ ] Update Android network CI validator to require the fixed repo identity and manifest checkout.
- [ ] Run both Android validator test scripts.

### Task 3: Android App Auth Runtime Proof

- [ ] Add a failing behavior test proving production auth wiring marks `UserCore` login-required and clears after a new token.
- [ ] Add the behavior test and existing UserCore durability test to `requiredAppNetworkingTests`.
- [ ] Replace synchronized-risky refresh client field access with an atomic or synchronized box.
- [ ] Run targeted app-networking tests.

### Task 4: Android Concurrent Failure Coalescing

- [ ] Add a failing coordinator test for overlapping `handleRefreshFailure(null)` calls across a generation change.
- [ ] Update pending clear coalescing to always add the computed generation for each failure.
- [ ] Run targeted coordinator tests.

### Task 5: Verification and Review

- [ ] Run `git diff --check` in iOS, Android root, and Android network submodule.
- [ ] Run targeted iOS and Android tests from Tasks 1-4.
- [ ] Run source validators; dirty-tree guards may still stop at the end in this dirty workspace.
- [ ] Dispatch final review agents for iOS auth, Android CI, and Android app auth.

## Self-Review

- No public API changes are required.
- URL/host/path/baseURL/upload-port defense changes are out of scope.
- GitHub branch protection remains a human-owned settings action.
- Cross-repo pin fetchability is finalized only after commit and push.
