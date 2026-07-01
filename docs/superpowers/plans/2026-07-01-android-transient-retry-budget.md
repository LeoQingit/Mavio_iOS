# Android Transient Retry Budget Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Android transient transport retry reject delays that exceed the remaining logical request budget before sleeping.

**Architecture:** Reuse the existing Android HTTP status retry budget model for transient transport failures. Keep the change internal to `TransportRetryPolicy` and `EndpointPipeline`, with no public API change and no change to 429/503 behavior.

**Tech Stack:** Kotlin, kotlinx-coroutines-test, Gradle `:mavio-network:test`.

---

### Task 1: Budget-Gate Android Transient Transport Retry

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [x] **Step 1: Write the failing test**

Add a focused test near the existing transport retry tests:

```kotlin
@Test
fun `transient transport retry exceeding remaining logical budget does not sleep or retry`() = runTest {
    val sleeps = mutableListOf<Duration>()
    val transport = ScriptedTransport(
        TransientTransportException("timeout"),
        response(statusCode = 200)
    )

    val error = assertFailsWith<NetworkError.RequestFailed> {
        pipeline(
            transport = transport,
            retrySleeper = sleeps::add,
            logicalTimeout = 1.nanoseconds
        ).send(endpoint(), progress = null)
    }

    assertIs<TransientTransportException>(error.cause)
    assertEquals(1, transport.requests.size)
    assertEquals(emptyList(), sleeps)
}
```

- [x] **Step 2: Run the focused test and verify red**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.transient transport retry exceeding remaining logical budget does not sleep or retry'
```

Expected: FAIL because the current transient retry path sleeps before checking the logical budget.

Observed: The first run was blocked by dependency resolution. The initial `1.seconds` budget was too broad because it still allowed the first retry delay, so the test was refined to the deterministic exhausted-budget case `1.nanoseconds`.

- [x] **Step 3: Implement the internal budget parameter**

Update `TransportRetryPolicy.decision(error, endpoint, attempt)` to accept `remainingLogicalBudget: Duration` and return `DoNotRetry` when `retryDelay(attempt) > remainingLogicalBudget`.

- [x] **Step 4: Wire both transient failure call sites**

In `EndpointPipeline`, pass `remainingLogicalBudget(logicalDeadlineNanos)` to both transient retry decisions: the `NetworkError` catch path and the generic `Exception` catch path.

- [x] **Step 5: Run focused tests**

Run the new focused test plus existing retry coverage:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.*retry*'
```

Expected: PASS.

Observed: PASS.

- [x] **Step 6: Run package tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

Expected: PASS.

Observed: PASS.
