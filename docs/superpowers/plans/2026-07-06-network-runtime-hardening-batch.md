# Network Runtime Hardening Batch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the approved runtime and HITL redaction risks while preserving public API and current parity decisions.

**Architecture:** Apply narrow changes at existing ownership and transport boundaries. Script hardening remains validator-driven. Runtime changes use existing lifecycle locks and test hooks rather than new public API.

**Tech Stack:** Swift/XCTest/Xcode, Kotlin/JUnit/Gradle, Bash, Ruby validator.

---

## Files

- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `Scripts/validate-network-ci-config.rb`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

## Task 1: HITL Redaction and Marker Strictness

- [x] Add validator probes that fail because camelCase `mavioVerificationCodeFile` values are not redacted and malformed cleanup marker lines are preserved.
- [x] Update `redact_stream` and timeout command rendering to redact camelCase verification-code file arguments.
- [x] Update marker-preserving redaction to preserve only well-formed cleanup marker lines.
- [x] Print failed phase logs by basename in summaries, failure context, and preflight attribution.
- [x] Run `ruby Scripts/validate-network-ci-config.rb && bash -n Scripts/run-cross-platform-network-tests.sh Scripts/run-real-backend-tests.sh`.

## Task 2: iOS Refresh Client Lifecycle

- [x] Add `NetworkWiringTests` coverage proving coordinator close cannot race a refresh loader through an unlocked box.
- [x] Replace direct `RefreshClientBox.client` access with locked `set`, `get`, and `closeAndClear` methods.
- [x] Make the refresh client borrow the app managed session while the main client owns it.
- [x] Add/adjust tests proving coordinator close clears/closes refresh state without invalidating the main session owner early.
- [x] Add default app-auth close-chain coverage for app-created managed sessions.
- [x] Run focused `xcodebuild test` for affected `NetworkWiringTests`.

## Task 3: iOS ManagedURLSession Task Creation Race

- [x] Add package tests that invalidating a managed session before data and upload task creation returns `NetworkError.invalidRequest`.
- [x] Route managed task creation through the invalidation lock and active-state check.
- [x] Preserve delegate collector registration and unregister behavior.
- [x] Run focused `swift test --package-path Packages/MavioNetwork`.

## Task 4: Upload Fingerprint Cancellation and Replay Validation

- [x] Add iOS test coverage for cancellation during fingerprint hashing.
- [x] Add Android test coverage for cancellation during fingerprint hashing.
- [x] Add cancellation checks inside iOS `UploadFileFingerprint.sha256`.
- [x] Add coroutine cancellation checks inside Android `UploadFileFingerprint.sha256`.
- [x] Align iOS with Android by validating the private upload snapshot fingerprint before each replay attempt.
- [x] Reduce Android production-artifact test-hook misuse surface with `@JvmSynthetic`.
- [x] Run focused iOS and Android upload snapshot tests.

## Task 5: Verification and Review

- [x] Run iOS script validator and syntax checks.
- [x] Run focused iOS package/app tests.
- [x] Run focused Android core tests.
- [x] Run `git diff --check` in both repos.
- [x] Dispatch read-only review agents for lifecycle, scripts, upload cancellation, and interaction risk.
