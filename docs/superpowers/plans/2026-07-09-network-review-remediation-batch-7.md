# Network Review Remediation Batch 7 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest review findings with source-verifiable guards and cross-platform runtime-contract tests.

**Architecture:** Keep runtime semantics minimal and aligned. Strengthen CI trust scripts as verifiers, not mutators; keep remote settings as HITL when credentials are absent.

**Tech Stack:** Bash, Ruby, Swift/XCTest, Kotlin/JUnit/Gradle.

---

### Task 1: Branch Protection Trust Source

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/verify-branch-protection.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] Add verifier fixture helpers or shell functions that normalize required checks into `context<TAB>source` rows.
- [ ] Require each required check to have GitHub Actions source (`app_id`/`integration_id` `15368` or slug/name `github-actions` when exposed).
- [ ] Add `LeoQingit/MavioNetworkAndroid` with `android-network-ci-configuration` and `android-network-unit` required contexts.
- [ ] Add a CI config-gate step that runs `Scripts/verify-branch-protection.sh` only when `GH_TOKEN` is available; otherwise it emits an explicit notice and skips remote verification.
- [ ] Extend `validate-network-ci-config.rb` to assert the verifier step exists, is credential-gated, and does not run as a silent no-op.

### Task 2: Retry and Upload Runtime Contracts

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/RetryHTTPStatusContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/UploadProgressReporter.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/RetryHttpStatusContractFixtureTest.kt`

- [ ] Add failing pipeline tests for replay-safe POST body and upload HTTP 503 retry fixture cases on iOS and Android.
- [ ] Teach the iOS retry fixture scripted session to execute both `data` and `upload` paths.
- [ ] Add failing iOS upload-progress reporter test for explicit initial `0.0`.
- [ ] Emit initial `0.0` from the iOS reporter when a progress handler is attached.

### Task 3: Test-Trust Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/App/ContentView.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppNetworkingGradleSmokeTest.kt`

- [ ] Replace spoofable ContentView source-shape assertions with behavior-oriented branch view tests using testable branch content helpers.
- [ ] Make Android validator behavior tests fail when strict iOS checkout mode is set and the checkout is missing.
- [ ] Add Gradle smoke assertions over exported task constants or task names that are less dependent on inert string placement.

### Task 4: Tracker and Documentation Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-followup-phase-3-gemini-upload-snapshot.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-08-network-runtime-review-remediation.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-28-network-unit-required-release-gate.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`

- [ ] Correct Gemini file upload replay notes to reflect disabled transient retry for direct upload/finalize.
- [ ] Mark superseded runtime remediation issue complete with pointers to later tests.
- [ ] Replace stale prefixed required-check names with current job context names.
- [ ] Document accepted Gemini memory-backed no-hard-cap risk as a deliberate policy.
