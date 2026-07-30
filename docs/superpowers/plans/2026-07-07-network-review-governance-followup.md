# Network Review Governance Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close approved review-governance and low-risk runtime hardening gaps without changing pending strategy decisions.

**Architecture:** Keep changes fixture-driven, validator-driven, and narrowly scoped to existing test and lifecycle boundaries. Avoid public API expansion.

**Tech Stack:** Swift/XCTest, Kotlin/JUnit/Gradle/Jacoco, Bash, Ruby.

---

## Files

- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Modify: `NetworkContractFixtures/auth-401-replay.json`
- Create: `NetworkContractFixtures.sha256`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures/auth-401-replay.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures.sha256`
- Modify: `Scripts/validate-network-ci-config.rb`
- Modify: `Scripts/run-real-backend-tests.sh`
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`

## Task 1: iOS Fixture Governance

- [ ] Add a failing iOS test that requires every fixture file to match a checked-in SHA-256 manifest.
- [ ] Generate `NetworkContractFixtures.sha256` for current iOS fixtures.
- [ ] Replace brittle source-string auth policy assertions with whitespace-tolerant regex or behavior assertions.
- [ ] Run focused iOS fixture/auth policy tests.

## Task 2: Auth-401 Replay Fixture Coverage

- [ ] Add shared fixture case `refreshable-get-retries-503-before-401-replay`.
- [ ] Add shared fixture case `refreshable-post-body-never-does-not-replay-401`.
- [ ] Copy fixture updates to Android test resources and update Android fixture manifest.
- [ ] Run iOS and Android auth-401 contract tests.

## Task 3: HITL Encoding and Redaction

- [ ] Add validator self-protection for UTF-8 external/default encodings.
- [ ] Add validator probes for camelCase and Gradle `-P` verification-code file arguments in both runner scripts.
- [ ] Update `run-real-backend-tests.sh` redaction to match cross-platform runner semantics.
- [ ] Run validator under normal locale and `LC_ALL=C LANG=C`.

## Task 4: iOS Session Lifecycle Fallback

- [ ] Add a package source-shape or behavior test that delegate-backed session collection cannot bypass `ManagedURLSession`.
- [ ] Remove nullable fallback task creation from managed delegate collection paths.
- [ ] Move upload file existence checking outside the invalidation lock if it can be done without weakening the active-state guard.
- [ ] Run focused package lifecycle tests.

## Task 5: Android Coverage Gate

- [ ] Expand `criticalNetworkCoverageClassIncludes` to include `EndpointFailureClassifier`, `NetworkError`, `AuthSession`, and `ResponseDecoder`.
- [ ] Add Jacoco branch coverage threshold for the critical class set.
- [ ] Run `:mavio-network:check`.

## Task 6: Final Verification

- [ ] Run iOS script validator and focused Swift/Xcode tests.
- [ ] Run Android focused tests and coverage gate.
- [ ] Run `git diff --check` in iOS, iOS package, Android, and Android package.
- [ ] Summarize any remaining strategy-only decisions separately.
