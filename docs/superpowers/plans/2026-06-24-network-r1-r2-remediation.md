# Network R1/R2 Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix two verified network/auth behavior defects: transport retry budget must not be consumed by auth replay, and tokens with unknown expiry must not be treated as permanently valid.

**Architecture:** Keep the public API stable. In `EndpointPipeline`, separate the diagnostic request attempt from the transport retry attempt used by `TransportRetryPolicy`. In app auth state, treat `Token.expiresAt == nil` as refresh-required while preserving passive 401 fallback behavior.

**Tech Stack:** Swift, XCTest, Swift Package Manager, Xcode iOS test build.

---

### Task 1: Split Transport Retry Budget From Auth Replay

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing package test**

Add an integration-style test that sends a refreshable GET whose first response is 401, refresh succeeds, then the replayed request hits two transient transport failures before succeeding. Expected behavior: four network sends total and two transport sleeps after the auth replay.

- [ ] **Step 2: Run focused package test and confirm RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testRefreshReplayDoesNotConsumeTransportRetryBudget'
```

Expected: FAIL because the replayed request only receives one remaining transport retry under the shared `attempt` counter.

- [ ] **Step 3: Implement minimal split counter**

Thread a new `transportAttempt` parameter through `EndpointPipeline.execute`. Increment it only for transport retries. Keep existing `attempt` as the diagnostic request-attempt counter and continue incrementing it for every network send, including auth replay.

- [ ] **Step 4: Verify package GREEN**

Run the focused test and the nearby retry/auth tests:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/testRefreshReplayDoesNotConsumeTransportRetryBudget|NetworkPipelineTests/testReplaySafeGetRetriesTransientTimeoutAndUsesInjectedSleeper|EndpointAuthPolicyTests/testRefreshableEndpoint401RefreshRetryUsesRealURLSessionAndReplaysBody'
```

### Task 2: Treat Unknown Token Expiry As Refresh Required

**Files:**
- Modify: `Mavio/Domain/UserCore.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing app wiring test**

Add a test that stores `Token(token: "unknown-expiry-token", expiresAt: nil)`, uses `AppAuthSessionCoordinator.accessToken(policy: .reuseIfValid)`, and asserts the refresh loader is called and the returned token is committed.

- [ ] **Step 2: Run focused app test and confirm RED**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshesTokenWithUnknownExpiry CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because `Token.nearlyExpired()` currently returns `false` when `expiresAt == nil`.

- [ ] **Step 3: Implement minimal token expiry fix**

Change `Token.nearlyExpired` so `expiresAt == nil` returns `true`.

- [ ] **Step 4: Verify app GREEN**

Run the focused app test plus existing valid/expired token auth wiring tests.

### Task 3: Final Verification

- [ ] **Step 1: Run full package tests**

```bash
swift test --package-path Packages/MavioNetwork
```

- [ ] **Step 2: Run iOS test build**

```bash
xcodebuild build-for-testing -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

- [ ] **Step 3: Commit package and parent changes**

Commit package changes first, then commit the parent gitlink and app/test changes.
