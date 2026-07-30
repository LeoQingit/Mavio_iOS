# Network Review Follow-Up Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest actionable runtime/parity findings while explicitly tracking HITL API and repository-governance decisions.

**Architecture:** Use narrow vertical fixes at the existing runtime seams: iOS body collection/classification, real-backend shell phase orchestration, Android Gradle test worker configuration, and Android auth close behavior. Public API changes and branch-protection requirements become issue-tracked decisions rather than hidden implementation changes.

**Tech Stack:** Swift Package tests, XCTest/Swift Testing, Bash/Ruby CI validators, Gradle/Kotlin/JUnit.

---

### Task 1: iOS Oversized Backend Summary From Collected Bodies

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointFailureClassifier.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`

- [x] **Step 1: Write a failing test**

Add a test that builds a `CollectedHTTPBody` whose retained bytes are capped but whose observed byte count exceeds `NetworkError.maxRetainedBodyBytes`. The HTTP failure should still surface the backend code/message summary.

- [x] **Step 2: Run the focused iOS test**

Run: `swift test --package-path Packages/MavioNetwork --filter NetworkErrorBackendTests`

Expected before implementation: the new collected-body test fails because summary decoding only sees retained data length.

- [x] **Step 3: Implement body-aware backend summary decoding**

Add a `CollectedHTTPBody` overload or equivalent helper that treats `body.retainedResponseBody.isTruncated` as the summary signal. Update unauthorized and non-401 HTTP classification to call the body-aware path.

- [x] **Step 4: Re-run focused tests**

Run: `swift test --package-path Packages/MavioNetwork --filter NetworkErrorBackendTests`

Expected after implementation: pass.

### Task 2: Real Backend Phase Timeout Cleanup Budget

**Files:**
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `Scripts/validate-network-ci-config.rb`

- [x] **Step 1: Add validator coverage**

Extend the Ruby validator to require phase-specific emergency-timeout budgets, not only `timeout + cleanup grace`.

- [x] **Step 2: Run validator and observe failure**

Run: `ruby Scripts/validate-network-ci-config.rb`

Expected before implementation: fail on the new timeout-shape assertion.

- [x] **Step 3: Broaden the outer timeout**

Change `run_phase` so the parent timeout is an emergency guard with enough room for child timeout plus Android boot/install/test/diagnostics/cleanup paths, while still bounded.

- [x] **Step 4: Re-run shell syntax and validator**

Run: `bash -n Scripts/run-cross-platform-network-tests.sh && ruby Scripts/validate-network-ci-config.rb`

Expected after implementation: pass.

### Task 3: Android Strict Fixture System Property Forwarding

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`

- [x] **Step 1: Inspect current Gradle worker forwarding**

Confirm `mavio.networkContractFixtures` is forwarded and `mavio.requireExternalContractFixtures` is not.

- [x] **Step 2: Forward the strict property**

Forward `mavio.requireExternalContractFixtures` from system or Gradle properties into `tasks.test` workers.

- [x] **Step 3: Run a strict Android test command**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`: `MAVIO_REQUIRE_EXTERNAL_CONTRACT_FIXTURES=1 ./gradlew --no-daemon -Dmavio.requireExternalContractFixtures=true :mavio-network:test`

Expected after implementation: tests see strict mode and pass when fixtures are present.

### Task 4: Auth Refresh Close/Fatal Semantics

**Files:**
- Inspect and modify as needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`
- Inspect and modify as needed: `Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthSessionCoordinating.swift`
- Inspect and modify as needed: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`

- [x] **Step 1: Add or identify focused tests**

Use existing auth coordinator tests where possible. Prefer a failing test that proves fatal close failures are observable and not swallowed.

- [x] **Step 2: Apply low-risk implementation**

Remove broad fatal swallowing from Android fire-and-forget close. Only add iOS close semantics if a synchronous, non-breaking seam exists; otherwise publish the API decision issue.

- [x] **Step 3: Run focused auth tests**

Run platform-specific auth tests and record any API-decision blockers.

### Task 5: Upload Timeout Semantics And Remaining Governance

**Files:**
- Modify docs/issues under `docs/superpowers/issues/`
- Inspect Android upload timeout code before deciding implementation.

- [x] **Step 1: Verify Android write-timeout behavior**

Read the OkHttp transport path and determine whether a per-request write timeout can be applied without a public API change or heavy client cloning.

- [x] **Step 2: Fix or document**

If there is a narrow interceptor seam, add same-semantics write timeout tests and implementation. If not, document the intentional remaining semantic difference in an issue.

- [x] **Step 3: Normalize issue statuses**

Update the follow-up issues so ready, blocked, and HITL states are explicit.

### Task 6: Final Verification And Multi-Agent Review

**Files:**
- No direct write scope unless reviewers find concrete bugs.

- [x] **Step 1: Run focused verification**

Run the iOS, Android, shell, and Ruby checks changed by this pass.

- [x] **Step 2: Spawn independent review agents**

Dispatch multiple subagents to review runtime behavior, iOS/Android parity, CI scripts, and code quality.

- [x] **Step 3: Address validated findings**

Only fix findings that are confirmed against source and are in this pass scope.
