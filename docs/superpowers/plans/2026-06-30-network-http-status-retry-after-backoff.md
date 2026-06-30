# Network HTTP Status Retry-After Backoff Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Retry replay-safe HTTP `429` and `503` responses with bounded Retry-After backoff on iOS and Android without new public API.

**Architecture:** Add an internal HTTP status retry decision beside the existing transient transport retry decision. The pipeline checks the response status before terminal failure classification, sleeps through the existing cancellable retry sleeper when permitted, and recurses with the same total attempt budget.

**Tech Stack:** Swift Package Manager/XCTest, Kotlin/JUnit/Gradle, shared JSON contract fixture.

---

### Task 1: Shared HTTP Status Retry Contract

**Files:**
- Create: `NetworkContractFixtures/retry-http-status.json`
- Create or modify Android mirror fixture path if required by existing fixture layout.

- [ ] **Step 1: Add the shared fixture**

Create `NetworkContractFixtures/retry-http-status.json` with cases for:

```json
[
  {
    "name": "automatic-get-429-retry-after-delta",
    "method": "GET",
    "task": "plain",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "automatic",
    "status": 429,
    "retryAfter": "2",
    "attempt": 1,
    "remainingBudgetMillis": 60000,
    "expectedRetry": true,
    "expectedDelayMillis": 2000
  },
  {
    "name": "automatic-post-body-429-does-not-retry",
    "method": "POST",
    "task": "body",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "automatic",
    "status": 429,
    "retryAfter": "1",
    "attempt": 1,
    "remainingBudgetMillis": 60000,
    "expectedRetry": false
  },
  {
    "name": "explicit-replay-safe-post-503-retries",
    "method": "POST",
    "task": "body",
    "replayPolicy": "replaySafe",
    "transportRetryPolicy": "retryTransientFailures",
    "status": 503,
    "retryAfter": "1",
    "attempt": 1,
    "remainingBudgetMillis": 60000,
    "expectedRetry": true,
    "expectedDelayMillis": 1000
  },
  {
    "name": "disabled-get-503-does-not-retry",
    "method": "GET",
    "task": "plain",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "disabled",
    "status": 503,
    "retryAfter": "1",
    "attempt": 1,
    "remainingBudgetMillis": 60000,
    "expectedRetry": false
  },
  {
    "name": "status-500-does-not-retry",
    "method": "GET",
    "task": "plain",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "automatic",
    "status": 500,
    "retryAfter": "1",
    "attempt": 1,
    "remainingBudgetMillis": 60000,
    "expectedRetry": false
  },
  {
    "name": "retry-after-over-cap-clamps",
    "method": "GET",
    "task": "plain",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "automatic",
    "status": 429,
    "retryAfter": "3600",
    "attempt": 1,
    "remainingBudgetMillis": 60000,
    "expectedRetry": true,
    "expectedDelayMillis": 5000
  },
  {
    "name": "invalid-retry-after-falls-back",
    "method": "GET",
    "task": "plain",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "automatic",
    "status": 503,
    "retryAfter": "not-a-date",
    "attempt": 1,
    "remainingBudgetMillis": 60000,
    "expectedRetry": true,
    "expectedDelayRangeMillis": [200, 300]
  },
  {
    "name": "attempt-three-does-not-retry",
    "method": "GET",
    "task": "plain",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "automatic",
    "status": 429,
    "retryAfter": "1",
    "attempt": 3,
    "remainingBudgetMillis": 60000,
    "expectedRetry": false
  },
  {
    "name": "retry-after-exceeding-budget-does-not-retry",
    "method": "GET",
    "task": "plain",
    "replayPolicy": "automatic",
    "transportRetryPolicy": "automatic",
    "status": 429,
    "retryAfter": "5",
    "attempt": 1,
    "remainingBudgetMillis": 1000,
    "expectedRetry": false
  }
]
```

- [ ] **Step 2: Commit the fixture**

Commit the shared fixture before platform implementation so both platform tasks consume the same contract.

### Task 2: iOS HTTP Status Retry

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/TransportRetryPolicy.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Create or modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/RetryHTTPStatusContractFixtureTests.swift`

- [ ] **Step 1: Write iOS RED tests**

Add focused tests that currently fail:

- GET/plain `429 Retry-After: 2` then `200` retries once, sleeps 2 seconds, request count is 2.
- `500 Retry-After: 1` remains terminal with one request and no sleep.
- POST/body automatic `429` remains terminal with one request and no sleep.
- replay-safe POST/body with `.retryTransientFailures` retries `503`.
- attempt budget stops after three status attempts.
- `Retry-After: 3600` sleeps 5 seconds, not 3600.
- `Retry-After: 5` with remaining budget 1 second does not retry.

Run focused RED:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testHTTPStatusRetry
```

Expected: FAIL because current iOS code never retries HTTP 429/503.

- [ ] **Step 2: Implement internal iOS decision**

Add an internal HTTP status retry decision that:

- Checks `attempt < 3`.
- Calls the existing replay gate through endpoint transport retry policy.
- Allows only 429 and 503.
- Parses Retry-After delta seconds or RFC 1123 HTTP-date.
- Clamps valid server delay to 5 seconds.
- Falls back to existing exponential delay for absent/invalid Retry-After.
- Returns no retry when delay exceeds remaining logical send budget.

- [ ] **Step 3: Wire iOS pipeline**

Before failure classification in `EndpointPipeline`, call the HTTP status retry decision. If retrying, sleep with `sleepBeforeTransportRetry(delay:)` and recurse with `attempt + 1` and `transportAttempt + 1`.

- [ ] **Step 4: Run iOS GREEN**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: all `NetworkPipelineTests` pass.

### Task 3: Android HTTP Status Retry

**Files:**
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Create or modify: `mavio-network/src/test/kotlin/com/mavio/network/RetryHttpStatusContractFixtureTest.kt`

- [ ] **Step 1: Write Android RED tests**

Add focused tests mirroring iOS:

- GET/plain `429 Retry-After: 2` then `200` retries once, sleeps 2 seconds, request count is 2.
- `500 Retry-After: 1` remains terminal with one request and no sleep.
- POST/body automatic `429` remains terminal with one request and no sleep.
- replay-safe POST/body with `RetryTransientFailures` retries `503`.
- attempt budget stops after three status attempts.
- `Retry-After: 3600` sleeps 5 seconds, not 3600.
- `Retry-After: 5` with remaining budget 1 second does not retry.

Run focused RED:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*HTTP status retry*'
```

Expected: FAIL because current Android code never retries HTTP 429/503.

- [ ] **Step 2: Implement Android decision**

Add an internal HTTP status retry decision that matches iOS: same status set, replay gate, three-attempt budget, Retry-After parser, 5 second cap, invalid fallback, and remaining budget check.

- [ ] **Step 3: Wire Android pipeline**

Before `handleUnacceptableStatus`, call the status retry decision. If retrying, call existing `sleepBeforeTransportRetry(delay)` and recurse with `attempt + 1` and `transportAttempt + 1`.

- [ ] **Step 4: Run Android GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

Expected: all Android network module tests pass.

### Task 4: Docs, Review, and Commits

**Files:**
- Modify: `docs/superpowers/issues/2026-06-30-network-http-status-retry-after-backoff.md`
- Update platform network contract docs that still claim 429/503/Retry-After never retry.

- [ ] **Step 1: Update docs**

Record the new contract: replay-safe 429/503 may retry, Retry-After is bounded, `disabled` disables it, and 500 still does not retry.

- [ ] **Step 2: Run final verification**

Run focused and regression tests for both platforms.

- [ ] **Step 3: Subagent review**

Dispatch spec and code-quality review agents for the final diff. Fix any P1/P2 findings before committing.

- [ ] **Step 4: Commit by repository boundary**

Commit shared docs/fixture in the iOS root, iOS package changes in `Packages/MavioNetwork`, Android nested changes in `mavio-network`, and root submodule pointers as needed. Do not touch unrelated untracked files or Android root `settings.gradle.kts`.
