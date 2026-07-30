# Network Red-Team Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the July 8 red-team findings that can cause CI false greens, Android auth lifecycle drift, or cross-platform auth invalidation divergence.

**Architecture:** Keep each fix behind an existing validator, runtime lifecycle API, or app-state boundary. Do not add public network API unless a phase explicitly requires it. Preserve the prior decision that Gemini memory-backed uploads remain documented small-payload APIs without a hard cap.

**Tech Stack:** Ruby/Bash GitHub Actions validators, Swift/XCTest, Kotlin/JUnit/Gradle/Jacoco.

---

## File Structure

- `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`: iOS workflow validator hardening and self-probes.
- `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`: only if validator requires explicit guard configuration.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`: coverage XCTest execution proof.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`: Android workflow validator hardening.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`: dependency verification XML/policy validation.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`: red-team validator fixtures.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`: close/drain semantics.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`: close/drain tests.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`: proactive refresh failure preservation.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`: proactive refresh parity tests.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`: Android login-required app-state signal.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`: app-state invalidation behavior tests.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`: app-networking critical coverage gate.
- `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`: iOS behavior tests replacing source-only guards where practical.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`: fixture exact-name tests.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`: fixture exact-name/external-source tests.

## Tasks

### Task 1: iOS CI False-Green Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`

- [ ] Add a validator self-probe where `.github/workflows/network-unit.yml` has job-level `if: ${{ false }}` on a required job. Run `ruby Scripts/validate-network-ci-config.rb` and verify it fails before the fix.
- [ ] Reject job-level `if` on required network jobs and required check contexts.
- [ ] Add a validator self-probe where workflow or job env sets `BASH_ENV` to a file that lowers coverage thresholds. Verify it fails before the fix.
- [ ] Reject `BASH_ENV`, `ENV`, `RUBYOPT`, and similar shell startup/env injection keys at workflow, job, and step env unless explicitly allowlisted.
- [ ] Add coverage-gate execution proof by reusing the unit-gate xcresult suite assertion or an equivalent `xcresulttool` check.
- [ ] Run `ruby Scripts/validate-network-ci-config.rb`.
- [ ] Run the narrow coverage script syntax/self-probe path, or the full coverage gate if local Xcode state permits.

### Task 2: Android CI and Gradle Validator Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

- [ ] Add a failing test fixture where a local composite action rewrites `./gradlew` after validators.
- [ ] Reject local `uses: ./...` actions in Android network CI workflows.
- [ ] Add a failing test fixture where `<verify-metadata>true</verify-metadata>` appears only inside an XML comment while the real value is false.
- [ ] Parse Gradle verification configuration with REXML and require real `verify-metadata=true` and `verify-signatures=false`.
- [ ] Add a failing fixture where required components exist but have no artifact SHA-256 while unrelated components do.
- [ ] Require each configured required component to contain at least one artifact-level SHA-256.
- [ ] Run `bash Scripts/validate-gradle-dependency-verification-tests.sh`.
- [ ] Run `bash Scripts/validate-gradle-dependency-verification.sh` and `bash Scripts/validate-network-ci-config.sh`.

### Task 3: Android Auth Lifecycle and Proactive Refresh Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] Add a failing test showing `close()` does not surface drain cleanup failure as an uncaught background exception, while `closeAndDrain()` can still observe it.
- [ ] Change background close drain to complete the shared close result without rethrowing from the launched coroutine.
- [ ] Add failing tests for `closeAndDrain()` when commit/discard throws a non-fatal exception.
- [ ] Define and implement the close-drain rule: drain must fail for cleanup failures that indicate owned refresh session cleanup did not complete, not only fatal `Error`.
- [ ] Add failing proactive refresh tests where no fallback token exists and refresh throws `NetworkError.RequestFailed` or `TokenRefreshFlightError(IllegalStateException)`.
- [ ] Preserve and throw the original refresh failure, do not rewrite to `InvalidRequest`, and match iOS notification semantics.
- [ ] Run targeted `:mavio-network:test` tests for `TokenRefreshCoordinatorTest` and `NetworkPipelineTest`.

### Task 4: Auth Invalidation App-State Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/user/UserCore.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-07-production-auth-invalidation-hitl.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-07-production-auth-invalidation-wiring.md`

- [ ] Add a failing Android app-networking behavior test that terminal auth invalidation calls a login-required app-state signal.
- [ ] Implement the smallest Android app-state signal compatible with current app architecture.
- [ ] Keep iOS behavior as the target semantic and add/keep behavior tests proving notification-driven login-required state.
- [ ] Mark the HITL issue decision as resolved with target semantics and mark wiring issue complete with cross-reference.
- [ ] Run targeted app-networking tests and iOS `NetworkWiringTests` target if local tooling permits.

### Task 5: Test-Trust Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Modify as needed: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] Add app-networking Jacoco critical class presence/per-class failing tests or Gradle verification rules for `MavioAPIClient` and auth/session coordinator classes.
- [ ] Add exact fixture case-name tests and duplicate-name rejection on iOS and Android.
- [ ] Require Android external canonical fixtures in CI while preserving local bundled fallback for isolated developer runs.
- [ ] Replace the highest-risk iOS source-string wiring checks with behavior tests where injection points already exist.
- [ ] Run targeted fixture tests, app-networking check, and iOS wiring tests if local tooling permits.

## Final Verification

- [ ] `/Users/leoqin/Developer/Mavio/mavio_ios`: `ruby Scripts/validate-network-ci-config.rb`
- [ ] `/Users/leoqin/Developer/Mavio/mavio_android`: `bash Scripts/validate-gradle-dependency-verification-tests.sh`
- [ ] `/Users/leoqin/Developer/Mavio/mavio_android`: `bash Scripts/validate-gradle-dependency-verification.sh`
- [ ] `/Users/leoqin/Developer/Mavio/mavio_android`: `bash Scripts/validate-network-ci-config.sh`
- [ ] Targeted Swift tests for touched iOS package/app tests.
- [ ] Targeted Gradle tests for touched Android modules.
- [ ] `git diff --check` in both repositories.
