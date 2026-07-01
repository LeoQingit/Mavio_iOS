# Retry Composite Boundary Contract Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close RETRY-CAP with deterministic tests and documentation that prove the current retry/replay layers remain bounded without adding a new global attempt cap.

**Architecture:** Preserve production behavior. Add cross-platform characterization tests for a composite path that combines HTTP 503 retry, one 401 auth replay, and transient transport retry exhaustion. Document that boundedness comes from the existing per-layer guards: retry attempt budget, single auth replay, and request-level timeout budget.

**Tech Stack:** Swift Package Manager/XCTest, Kotlin/JUnit/Gradle, network review docs.

---

### Task 1: Characterize Composite Retry Boundaries

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`

- [x] **Step 1: Add the iOS composite retry test**

Add a test that scripts:

1. HTTP `503` with `Retry-After`.
2. HTTP `401` on the retried request.
3. Three transient transport failures after auth replay.
4. An unreachable success response.

Assert terminal request failure, five total requests, three retry sleeps, and the expected auth policy plus old/new bearer-token sequence.

- [x] **Step 2: Add the Android composite retry test**

Add the same scripted sequence in `NetworkPipelineTest`. Assert terminal `NetworkError.RequestFailed`, five total requests, three sleeps, and the expected old/new bearer-token sequence.

- [x] **Step 3: Document the accepted boundedness model**

Record that the framework intentionally does not add a fourth global-attempt cap in this slice. Boundedness is enforced by:

- transport/HTTP retry `attempt < 3`;
- one reactive auth replay through `hasRetriedAfterRefresh`;
- request-level logical/resource timeout budgets.

- [x] **Step 4: Run focused verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testHTTPRetryAuthReplayAndTransportRetryRemainBounded
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.http retry auth replay and transport retry remain bounded'
```

Expected: PASS.

Observed: PASS with:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testHTTPRetryAuthReplayAndTransportRetryRemainBounded
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testRefreshReplayDoesNotConsumeTransportRetryBudget --filter NetworkPipelineTests/testHTTPRetryAuthReplayAndTransportRetryRemainBounded --filter NetworkPipelineTests/testHTTPStatusRetryStopsAfterThreeAttempts
swift test --package-path Packages/MavioNetwork --quiet
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*retry*'
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```
