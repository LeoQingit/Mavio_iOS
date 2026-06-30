# Android Retry-After Fatal Error Escape Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ensure Android `Retry-After` HTTP-date parsing lets fatal JVM `Error` instances escape unchanged instead of falling back to exponential retry.

**Architecture:** Keep the F1 HTTP status retry model intact. Narrow only the local recovery boundary in `TransportRetryPolicy.retryAfterDelay` from `Throwable` capture to recoverable `Exception` capture.

**Tech Stack:** Kotlin, Gradle, kotlin.test, Android nested network module.

---

### Task 1: Retry-After Fatal Error Escape

**Files:**
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/RetryHttpStatusContractFixtureTest.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/TransportRetryPolicy.kt`

- [ ] **Step 1: Write the failing test**

Add this test to `RetryHttpStatusContractFixtureTest`:

```kotlin
@Test
fun `retry after fatal clock error escapes without fallback retry`() {
    val fatal = RetryAfterFatalTestError("fatal retry-after clock")

    val error = assertFailsWith<RetryAfterFatalTestError> {
        TransportRetryPolicy().decision(
            statusCode = 503,
            headers = mapOf("Retry-After" to listOf("Wed, 21 Oct 2037 07:28:00 GMT")),
            endpoint = retryableGetEndpoint(),
            attempt = 1,
            remainingLogicalBudget = 60.seconds,
            clockMillis = { throw fatal }
        )
    }

    assertSame(fatal, error)
}
```

Add these helpers if the test file does not already have an equivalent direct endpoint builder:

```kotlin
private fun retryableGetEndpoint(): Endpoint<EmptyResponse> {
    return Endpoint(
        destination = NetworkDestination.Mavio(MavioPath.dynamic("/fixture/retry-http-status"), MavioAuthPolicy.None),
        method = HttpMethod.Get,
        task = NetworkTask.Plain,
        responseDecoder = ResponseDecoder.empty(),
        replayPolicy = EndpointReplayPolicy.Automatic,
        transportRetryPolicy = EndpointTransportRetryPolicy.Automatic
    )
}

private class RetryAfterFatalTestError(message: String) : Error(message)
```

Also add imports for `assertFailsWith`, `assertSame`, and `kotlin.time.Duration.Companion.seconds` if they are not already present.

- [ ] **Step 2: Run focused RED**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.RetryHttpStatusContractFixtureTest.retry after fatal clock error escapes without fallback retry'
```

Expected: FAIL because current `runCatching` captures `Error`, returns `null`, and `decision` falls back to a normal retry delay.

- [ ] **Step 3: Implement minimal fix**

In `TransportRetryPolicy.retryAfterDelay`, replace the HTTP-date `runCatching` block:

```kotlin
return runCatching {
    val millis = ZonedDateTime
        .parse(value, DateTimeFormatter.RFC_1123_DATE_TIME)
        .toInstant()
        .toEpochMilli() - clockMillis()
    millis
        .takeIf { it >= 0 }
        ?.milliseconds
        ?.coerceAtMost(MaxServerRetryDelay)
}.getOrNull()
```

with:

```kotlin
return try {
    val millis = ZonedDateTime
        .parse(value, DateTimeFormatter.RFC_1123_DATE_TIME)
        .toInstant()
        .toEpochMilli() - clockMillis()
    millis
        .takeIf { it >= 0 }
        ?.milliseconds
        ?.coerceAtMost(MaxServerRetryDelay)
} catch (_: Exception) {
    null
}
```

- [ ] **Step 4: Run focused GREEN**

Run the same focused Gradle command. Expected: PASS.

- [ ] **Step 5: Run module regression**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

Expected: all Android network module tests pass.

- [ ] **Step 6: Close issue and commit**

Update `docs/superpowers/issues/2026-06-30-android-retry-after-fatal-error-escape.md`:

```markdown
Status: complete
```

Tick all acceptance criteria and add the RED/GREEN verification commands. Commit the Android nested network repo first, then commit any Android root submodule pointer change without staging the pre-existing `settings.gradle.kts` modification. Commit iOS-root issue/spec/plan docs separately.
