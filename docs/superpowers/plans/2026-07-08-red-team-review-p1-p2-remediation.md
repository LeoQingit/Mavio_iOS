# Red-Team Review P1/P2 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest red-team review findings that can make CI validate stale code, miss critical coverage, or drift auth/runtime parity.

**Architecture:** Keep fixes inside existing validators, app state, runtime auth policy, and fixture-loader tests. Do not add public network API and do not touch deferred URL/host/path/baseURL input-defense work. Treat GitHub branch protection as a human settings action verified by existing scripts, not as a source-code substitute.

**Tech Stack:** Swift/XCTest, Bash/Ruby validators, Kotlin/JUnit, Gradle/Jacoco.

---

## File Structure

- `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`: normalize iOS app critical coverage file paths.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`: add coverage probe for real `xccov` path shape and add `ContentView.swift` to dirty guard.
- `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/App/ContentView.swift`: avoid a false logged-in first render while durable login-required state loads.
- `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`: cover first-state/login-required view-state behavior.
- `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`: require the real dependency-verification validator step as part of workflow shape.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/AuthSession.kt`: preserve `TokenRefreshFlightError` for `ForceRefresh`.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`: lock ForceRefresh cancellation error shape.
- `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`: reject duplicate manifest fixture names.
- `/Users/leoqin/Developer/Mavio/mavio_ios/.github/network-ci/android-ref.txt` and `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`: update only after corresponding commits are fetchable, otherwise leave final action explicit.

## Tasks

### Task 1: iOS Coverage and Dirty-Tree Trust

- [ ] Add a failing validator probe where one critical file record has both `path: "/tmp/source/Mavio/Networking/File.swift"` and `name: "File.swift"` while `repo_root` is provided.
- [ ] Change `run-network-coverage.sh` so `path` is used directly when present, falling back to `name` only when `path` is absent.
- [ ] Add `Mavio/App/ContentView.swift` to `IOS_NETWORK_DIRTY_PATHS` and `assert_ios_dirty_path_coverage`.
- [ ] Run `ruby Scripts/validate-network-ci-config.rb`; expected result may stop at dirty-tree guard in this dirty workspace only after all self-probes pass.

### Task 2: Android Workflow Dependency-Verification Gate

- [ ] Add workflow-shape checks requiring `Validate Gradle dependency verification` to run `bash Scripts/validate-gradle-dependency-verification.sh`.
- [ ] Require that step to run before `Validate Gradle dependency verification tests`, before JDK setup/Gradle execution, and without `if` or `continue-on-error`.
- [ ] Run `bash Scripts/validate-network-ci-config.sh`; expected result may stop at dirty-tree guard in this dirty workspace only after workflow-shape checks pass.

### Task 3: Android Runtime and Fixture Parity

- [ ] Add or tighten a failing Kotlin test proving `ForceRefresh` close-during-commit surfaces `TokenRefreshFlightError(stage=Commit, underlying=CancellationException)`.
- [ ] Modify `AuthSession.kt` so cancellation unwrapping is limited to `ReuseIfValid`; `ForceRefresh` rethrows the original flight error.
- [ ] Add a Kotlin test proving duplicate fixture names in `NetworkContractFixtures.sha256` are rejected.
- [ ] Replace manifest `associate` with explicit duplicate detection.
- [ ] Run targeted `:mavio-network:test` tests for `TokenRefreshCoordinatorTest` and `ContractFixtureLoaderTest`.

### Task 4: iOS Login-Required First State

- [ ] Add a failing XCTest asserting a late-created `AppSessionViewState` starts in a non-logged-in/loading-safe state when durable `loginRequired` is already true.
- [ ] Change `AppSessionViewState` to represent an initial loading/unknown state separately from logged-in.
- [ ] Keep existing notification behavior and token-update clearing behavior.
- [ ] Run targeted `NetworkWiringTests` for the changed tests.

### Task 5: Final Verification and Review

- [ ] Run `git diff --check` in iOS root, Android root, and Android `mavio-network`.
- [ ] Run available targeted Swift and Gradle tests.
- [ ] Dispatch review agents for the touched slices.
- [ ] Update the issue status and list remaining GitHub settings/push actions.
