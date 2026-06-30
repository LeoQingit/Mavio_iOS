# Android Fatal JVM Errors Escape Network Recovery Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ensure fatal JVM `Error` instances escape Android network recovery paths unchanged instead of being wrapped or retried as ordinary network failures.

**Architecture:** Keep existing cancellation and recoverable exception behavior. Narrow business recovery catches from `Throwable` to `Exception` where wrapping/retry is intended, while leaving cleanup-only catches intact when needed for deferred completion or waiter cleanup.

**Tech Stack:** Kotlin, kotlinx.coroutines, JUnit/Kotlin test, Gradle.

---

### Task 1: Transport Fatal Error Escape

**Files:**
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [ ] **Step 1: Write the failing transport test**

Add a test to `NetworkPipelineTest`:

```kotlin
@Test
fun `transport fatal JVM error escapes without request failure wrapping`() = runTest {
    val fatal = OutOfMemoryError("fatal transport")
    val transport = ScriptedTransport(fatal)
    val client = testClient(transport)

    val error = assertFailsWith<OutOfMemoryError> {
        client.send(plainEndpoint())
    }

    assertTrue(error === fatal)
    assertEquals(1, transport.requests.size)
}
```

- [ ] **Step 2: Run focused RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.transport fatal JVM error escapes without request failure wrapping'
```

Expected: FAIL because the current `catch (Throwable)` wraps the fatal error as `NetworkError.RequestFailed`.

- [ ] **Step 3: Implement minimal transport change**

In `EndpointPipeline.execute`, change the final transport catch from `catch (error: Throwable)` to `catch (error: Exception)`. Keep the existing cancellation check and retry decision body unchanged.

- [ ] **Step 4: Run focused GREEN**

Run the same focused Gradle test and confirm it passes.

### Task 2: Decoder Fatal Error Escape

**Files:**
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/ResponseDecoder.kt`

- [ ] **Step 1: Write the failing decoder test**

Add a test to `NetworkPipelineTest`:

```kotlin
@Test
fun `decoder fatal JVM error escapes without decoding failure wrapping`() = runTest {
    val fatal = OutOfMemoryError("fatal decoder")
    val transport = ScriptedTransport(response(200, body = """{"ok":true}""".toByteArray()))
    val client = testClient(transport)
    val endpoint = Endpoint(
        destination = NetworkDestination.Mavio(MavioPath.static("/v1/items"), MavioAuthPolicy.None),
        method = HttpMethod.Get,
        task = NetworkTask.Plain,
        responseDecoder = ResponseDecoder.custom { _, _ -> throw fatal }
    )

    val error = assertFailsWith<OutOfMemoryError> {
        client.send(endpoint)
    }

    assertTrue(error === fatal)
    assertEquals(1, transport.requests.size)
}
```

- [ ] **Step 2: Run focused RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.decoder fatal JVM error escapes without decoding failure wrapping'
```

Expected: FAIL because `ResponseDecoder.decode` currently wraps the fatal error as `NetworkError.DecodingFailed`.

- [ ] **Step 3: Implement minimal decoder change**

In `ResponseDecoder.decode`, change the final catch from `catch (error: Throwable)` to `catch (error: Exception)`.

- [ ] **Step 4: Run focused GREEN**

Run the same focused Gradle test and confirm it passes.

### Task 3: Token Refresh Fatal Error Escape

**Files:**
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/TokenRefreshCoordinatorTest.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/auth/TokenRefreshCoordinator.kt`

- [ ] **Step 1: Write the failing refresh test**

Add a test to `TokenRefreshCoordinatorTest`:

```kotlin
@Test
fun `fatal JVM error during refresh load escapes without retry or flight wrapping`() = runTest {
    val fatal = OutOfMemoryError("fatal refresh")
    val loader = FailingRefreshLoader(fatal)
    val coordinator = TokenRefreshCoordinator()

    val error = assertFailsWith<OutOfMemoryError> {
        coordinator.refresh(loader)
    }

    assertTrue(error === fatal)
    assertEquals(1, loader.loadCount)
    assertEquals(0, loader.commitCount)
}
```

- [ ] **Step 2: Run focused RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.fatal JVM error during refresh load escapes without retry or flight wrapping'
```

Expected: FAIL because the load loop retries `Throwable` and outer flight wrapping converts the fatal error into refresh failure state.

- [ ] **Step 3: Implement minimal token refresh change**

In `TokenRefreshCoordinator`:

```kotlin
} catch (error: Exception) {
```

Use `Exception` rather than `Throwable` for the refresh load retry catch and the `refreshFlight` catch that converts flight failures into `TokenRefreshFlightError`. Keep cleanup-only `Throwable` catches inside `TokenRefreshFlight` unchanged so waiters are released and deferred state completes.

- [ ] **Step 4: Run focused GREEN**

Run the same focused Gradle test and confirm it passes.

- [ ] **Step 5: Add commit fatal coverage**

Add a second `TokenRefreshCoordinatorTest` case:

```kotlin
@Test
fun `fatal JVM error during refresh commit escapes without flight wrapping`() = runTest {
    val fatal = FatalTestError("fatal commit")
    val loader = CommitFailingRefreshLoader(fatal)
    val coordinator = TokenRefreshCoordinator()

    val error = assertFailsWith<FatalTestError> {
        coordinator.refreshFlight(loader, TokenRefreshScope())
    }

    assertEquals(fatal, error)
    assertEquals("fatal commit", error.message)
    assertEquals(1, loader.loadCount)
    assertEquals(1, loader.commitCount)
}
```

Expected RED before the commit catch is narrowed: `TokenRefreshFlightError` is thrown.

- [ ] **Step 6: Run commit fatal GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.TokenRefreshCoordinatorTest.fatal JVM error during refresh commit escapes without flight wrapping'
```

Expected: PASS after the commit wrapping catch uses `Exception`.

### Task 4: Wrapped Refresh Fatal Error Escape

**Files:**
- Modify: `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [ ] **Step 1: Write failing wrapped fatal tests**

Add these tests proving `TokenRefreshFlightError(underlying = fatal Error)` escapes before fallback decisions:

```kotlin
@Test
fun `proactive coordinated refresh fatal flight error escapes without current token fallback`() = runTest {
    val fatal = PipelineFatalTestError("fatal proactive refresh")
    val auth = ReuseFailureAuthSession(currentToken = "current-token", refreshError = fatal)
    val transport = ScriptedTransport(response(statusCode = 200))

    val error = assertFailsWith<PipelineFatalTestError> {
        client(transport = transport, authSession = auth).send(endpoint(auth = MavioAuthPolicy.Refreshable))
    }

    assertTrue(error === fatal)
    assertEquals(0, transport.requests.size)
    assertEquals(0, auth.failureReports)
}

@Test
fun `reactive coordinated refresh fatal flight error escapes without terminal unauthorized fallback`() = runTest {
    val fatal = PipelineFatalTestError("fatal coordinated reactive refresh")
    val auth = CoordinatedForceRefreshFailureAuthSession(currentToken = "current-token", refreshError = fatal)
    val transport = ScriptedTransport(response(statusCode = 401, body = "expired".encodeToByteArray()))

    val error = assertFailsWith<PipelineFatalTestError> {
        client(transport = transport, authSession = auth).send(endpoint(auth = MavioAuthPolicy.Refreshable))
    }

    assertTrue(error === fatal)
    assertEquals("Bearer current-token", transport.requests.single().headers["Authorization"])
    assertEquals(0, auth.failureReports)
}
```

- [ ] **Step 2: Run focused RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.proactive coordinated refresh fatal flight error escapes without current token fallback' --tests 'com.mavio.network.NetworkPipelineTest.reactive coordinated refresh fatal flight error escapes without terminal unauthorized fallback'
```

Expected: FAIL because current refresh failure handling treats non-`NetworkError` refresh failures as fallback or terminal unauthorized material.

- [ ] **Step 3: Implement minimal fatal underlying guard**

In `EndpointPipeline`, add:

```kotlin
private fun Throwable.throwIfJvmFatal() {
    if (this is Error) {
        throw this
    }
}
```

Call it on `TokenRefreshFlightError.underlying` and `AuthSessionReuseRefreshFailure.refreshError.underlying` before cancellation, failure-reporting, fallback, or terminal unauthorized decisions.

- [ ] **Step 4: Run focused GREEN**

Run the same focused command and confirm it passes.

### Task 5: Regression and Issue Closure

**Files:**
- Modify: `docs/superpowers/issues/2026-06-30-android-fatal-jvm-errors-escape-network-recovery.md`

- [ ] **Step 1: Run module regression**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

Expected: all Android network module tests pass.

- [ ] **Step 2: Mark issue complete**

Set issue `Status: complete`, tick acceptance criteria, and record RED/GREEN verification commands.

- [ ] **Step 3: Commit nested repo and root pointer**

Commit the nested Android network repo first, then commit the Android root submodule pointer if it changed. Do not touch the pre-existing root `settings.gradle.kts` modification.
