# Network Red-Team Remediation Implementation Plan

Status: complete. Verification and read-only review findings are incorporated below.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest ten-agent red-team findings without expanding public API or touching deferred URL input-defense scope.

**Architecture:** Keep runtime fixes inside existing transport and script seams. Make CI/test hardening observable through focused tests and validators, while tracking large version-governance work as explicit issues.

**Tech Stack:** Kotlin, OkHttp, kotlinx.coroutines test, Swift/XCTest, Bash, Ruby, Gradle, GitHub Actions.

---

### Task 1: Android OkHttp Fatal Throwable Handling

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [x] Add a failing test where a synthetic `ResponseBody.source().read` throws a custom `Error`.
- [x] Verify the old behavior times out or fails to deliver the error.
- [x] Catch `Throwable` inside `onResponse`, unregister the call, and resume the continuation with the original fatal throwable.
- [x] Keep ordinary `Exception` mapping through `NetworkError.RequestFailed`.
- [x] Run focused OkHttp transport tests.

### Task 2: Real-Backend Timeout And Secret Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`

- [x] Avoid equal nested phase/script timeouts by letting child scripts own their internal long-running timeout and cleanup traps.
- [x] Add `--no-daemon` to every scripted Gradle invocation that is wrapped by timeout.
- [x] Fix Android `run-as ... sh -c` quoting so `cat > files/...` actually writes the secret file.
- [x] Add iOS smoke cleanup fallback for both updated and original passwords.
- [x] Run shell syntax checks and real-backend config tests.

### Task 3: CI And Test-Signal Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-wrapper.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add a behavioral timeout command-rendering redaction probe.
- [x] Validate Gradle wrapper executable scripts as well as jars/properties.
- [x] Set Android workflow permissions to `contents: read`.
- [x] Make fixture mirror tests fail when strict external fixtures are required but no canonical root is available.
- [x] Increase or eliminate brittle `0.1s` queue-progress waits.
- [x] Add local `withTimeout` guards to the Android response collection cancellation test.

### Task 4: Documentation And Backlog State

**Files:**
- Modify/create local issue files under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`
- Modify plan status notes under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/plans/`

- [x] Mark completed execution plans as historical records.
- [x] Remove stale blockers from completed issues.
- [x] Add explicit backlog issues for AGP/KGP/Gradle matrix alignment and Gradle dependency verification.
- [x] Record verification evidence and remaining HITL limits.

### Task 5: Final Verification And Multi-Agent Review

- [x] Run focused Android transport tests.
- [x] Run iOS package tests for touched queue-progress tests.
- [x] Run script syntax checks, wrapper validation, fixture diff, and CI config validation.
- [x] Run Android network tests and Android test-host compile.
- [x] Dispatch read-only review agents over runtime, scripts/CI, and docs/backlog before final response.

## Verification Evidence

- iOS package: `swift test --package-path Packages/MavioNetwork` passed, 419 tests, 0 failures.
- Android network focused RED/GREEN: `./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.fatal throwable during response body collection reaches caller' --tests 'com.mavio.network.OkHttpTransportTest.closing after call registration prevents enqueue' --tests 'com.mavio.network.OkHttpTransportTest.closing after final closed check prevents enqueue' --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection' --rerun-tasks` passed.
- Android strict CI-equivalent gate: `MAVIO_NETWORK_CONTRACT_FIXTURES="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./gradlew --no-daemon -Dmavio.networkContractFixtures="$PWD/mavio-network/src/test/resources/NetworkContractFixtures" -Dmavio.requireExternalContractFixtures=true :mavio-network:check :mavio-app-networking:test` passed.
- Android test-host compile: `./gradlew --no-daemon :mavio-android-test-host:compileDebugAndroidTestKotlin` passed.
- Script and CI validator: `bash -n Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh Scripts/run-network-unit-tests.sh Scripts/run-network-coverage.sh && ruby Scripts/validate-network-ci-config.rb` passed.
- Android wrapper: `Scripts/validate-gradle-wrapper.sh` passed.
- Fixture mirror: `diff -qr NetworkContractFixtures /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures` passed.
- Whitespace: `git diff --check` passed in iOS root, Android root, and Android network submodule.

## Review Evidence

- Runtime review agent: PASS, no P0/P1/P2 findings.
- Scripts/secret review agent: initially found P1 ignored phase timeout and P2 unbounded app-private ADB secret operations; both fixed with outer timeout cleanup grace and `adb_run_as_with_timeout`.
- CI/test-signal review agent: initially found P1 Android standalone workflow did not enable strict fixture mode; fixed by adding explicit fixture root and strict mode to `.github/workflows/network-unit.yml`. Re-review found the mirror test still assumed sibling iOS; fixed by resolving the actual fixture root via `ContractFixtureLoader.fixturesRoot()`. Final re-review passed.
- Docs/parity review agent: initially found P2 verification evidence too thin and status not fully incorporated; fixed by adding this evidence section and issue-level verification notes.
