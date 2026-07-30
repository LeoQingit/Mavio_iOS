# iOS Exhausted-Retry First-401 Invalidation Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Report terminal refresh failure exactly once when iOS receives its first 401 after the shared retry budget is exhausted, without refreshing or sending another request.

**Architecture:** Extend the existing private terminal-notification predicate with one defaulted exhaustion reason. Only the early unauthorized retry-budget guard supplies that reason, preserving every other notification call site and keeping endpoint/auth/replay-safety checks centralized.

**Tech Stack:** Swift, Swift Concurrency, XCTest, Swift Package Manager.

## Global Constraints

- Follow `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/specs/2026-07-12-ios-exhausted-retry-first-401-invalidation-design.md` exactly.
- Use strict red-green-refactor; do not edit production code before the new assertion fails for the expected reason.
- Do not add an attempt, call `forceRefresh`, or change replay-safety rules.
- Preserve proactive-refresh-failure behavior.
- Do not change public API.
- Work with the dirty tree and do not revert unrelated changes.
- Do not stage or commit.

---

### Task 1: Report First 401 When Shared Retry Budget Is Exhausted

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

**Interfaces:**
- Consumes: `shouldNotifyTerminalRefreshFailure(for:statusCode:hasRetriedAfterRefresh:)` and the early unauthorized `canStartRetryAttempt` guard.
- Produces: `shouldNotifyTerminalRefreshFailure(for:statusCode:hasRetriedAfterRefresh:retryBudgetExhaustedBeforeFirstUnauthorized:)`, with the new argument defaulting to `false`.

- [x] **Step 1: Add the failing exact-once assertion**

In `testAuthReplayDoesNotStartAfterRetryBudgetIsExhausted`, read the existing auth-session failure count and assert one report while retaining all request, sleep, policy, header, and unauthorized assertions:

```swift
let handleRefreshFailureCount = await authSession.handleRefreshFailureCount()

XCTAssertEqual(handleRefreshFailureCount, 1)
```

- [x] **Step 2: Run the focused test and verify RED**

Run:

```bash
swift test \
  --package-path Packages/MavioNetwork \
  --filter NetworkPipelineTests/testAuthReplayDoesNotStartAfterRetryBudgetIsExhausted
```

Expected: FAIL with `XCTAssertEqual failed: ("0") is not equal to ("1")`; all existing request/policy/header assertions remain satisfied.

- [x] **Step 3: Extend the private predicate minimally**

Change the predicate signature and first guard condition only:

```swift
private func shouldNotifyTerminalRefreshFailure<Response: Sendable>(
    for endpoint: Endpoint<Response>,
    statusCode: Int,
    hasRetriedAfterRefresh: Bool,
    retryBudgetExhaustedBeforeFirstUnauthorized: Bool = false
) -> Bool {
    guard hasRetriedAfterRefresh || retryBudgetExhaustedBeforeFirstUnauthorized,
          authSession != nil,
          HTTPStatusCode(rawValue: statusCode) == .unauthorized,
          case .mavio(_, .refreshable) = endpoint.destination,
          EndpointReplayRules.allowsReplay(endpoint) else {
        return false
    }

    return true
}
```

At the first unauthorized `guard canStartRetryAttempt(...) else` call site, pass:

```swift
retryBudgetExhaustedBeforeFirstUnauthorized:
    !hasRetriedAfterRefresh && proactiveRefresh.failure == nil
```

Do not pass the new argument at any other call site.

- [x] **Step 4: Verify GREEN and focused regressions**

Run the focused test again, then run:

```bash
swift test \
  --package-path Packages/MavioNetwork \
  --filter NetworkPipelineTests/testReplayedUnauthorizedReportsRefreshFailureWhenRetryBudgetIsExhausted
```

Expected: both tests PASS, with no duplicate failure report.

- [x] **Step 5: Run full package verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork
```

Expected: all package tests PASS. If the previously documented process-level
Swift/XCTest teardown abort occurs only after every suite reports zero failures,
capture the distinction and run the repository's established package/gate
wrapper; do not report the raw process as passing.

- [x] **Step 6: Complete issue and self-review**

After independent review and fresh verification, update
`/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-12-ios-exhausted-retry-first-401-invalidation.md`
to `Status: complete` with RED/GREEN evidence. Run `git diff --check`. Do not
stage or commit.
