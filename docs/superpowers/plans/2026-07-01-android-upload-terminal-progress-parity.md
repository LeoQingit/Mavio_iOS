# Android Upload Terminal Progress Parity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Move Android upload terminal progress `1.0` to endpoint-success semantics so it is emitted only after successful response decoding.

**Architecture:** `OkHttpNetworkTransport` remains responsible for upload byte transfer and cancellation/failure cleanup, but no longer owns exact terminal completion. `EndpointPipeline` owns terminal upload completion and emits `1.0` only after acceptable status, body-limit enforcement, and decoder success.

**Tech Stack:** Kotlin, kotlinx.coroutines test, OkHttp MockWebServer, Android `mavio-network` Gradle tests.

## Execution Status

Complete as of 2026-07-01. See `docs/superpowers/issues/2026-07-01-android-upload-terminal-progress-parity.md` for RED/GREEN evidence and completion notes.

---

### Task 1: Add Pipeline Upload Terminal Progress Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [x] **Step 1: Write the failing pipeline tests**

Add these imports if missing:

```kotlin
import java.lang.IllegalStateException
import kotlin.test.assertContentEquals
```

Add these tests near the existing HTTP retry / pipeline behavior tests in `NetworkPipelineTest`:

```kotlin
@Test
fun `upload data emits terminal progress only after decoder succeeds`() = runTest {
    val progress = mutableListOf<Double>()
    val body = "decoded".encodeToByteArray()
    val transport = ScriptedTransport(response(statusCode = 200, body = body))

    val decoded = client(transport = transport).send(
        endpoint(
            method = HttpMethod.Post,
            task = NetworkTask.UploadData("payload".encodeToByteArray()),
            responseDecoder = ResponseDecoder.rawData()
        ),
        progress = progress::add
    )

    assertContentEquals(body, decoded)
    assertEquals(listOf(1.0), progress)
}

@Test
fun `upload data decoder failure does not emit terminal progress`() = runTest {
    val progress = mutableListOf<Double>()
    val transport = ScriptedTransport(response(statusCode = 200, body = "bad".encodeToByteArray()))

    assertFailsWith<NetworkError.DecodingFailed> {
        client(transport = transport).send(
            endpoint(
                method = HttpMethod.Post,
                task = NetworkTask.UploadData("payload".encodeToByteArray()),
                responseDecoder = ResponseDecoder.custom<EmptyResponse> { _, _ ->
                    throw IllegalStateException("decode failed")
                }
            ),
            progress = progress::add
        )
    }

    assertFalse(1.0 in progress)
}
```

- [x] **Step 2: Run the focused pipeline tests to verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.upload data emits terminal progress only after decoder succeeds' --tests 'com.mavio.network.NetworkPipelineTest.upload data decoder failure does not emit terminal progress'
```

Expected: first test fails because pipeline does not emit `1.0`; second may pass before implementation because scripted transport does not emit progress. Keep both because together they pin the endpoint-success boundary.

### Task 2: Move Terminal Progress Emission To EndpointPipeline

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

- [x] **Step 1: Implement minimal pipeline completion helper**

Replace the successful decode return block:

```kotlin
return try {
    endpoint.responseDecoder.decode(
        HttpResponseMetadata(response.statusCode, response.headers),
        body
    )
} catch (error: CancellationException) {
```

with:

```kotlin
return try {
    val decoded = endpoint.responseDecoder.decode(
        HttpResponseMetadata(response.statusCode, response.headers),
        body
    )
    emitUploadCompletionIfNeeded(endpoint.task, progress)
    decoded
} catch (error: CancellationException) {
```

Add this helper inside `EndpointPipeline`:

```kotlin
private fun emitUploadCompletionIfNeeded(task: NetworkTask, progress: ((Double) -> Unit)?) {
    when (task) {
        is NetworkTask.UploadData,
        is NetworkTask.UploadFile -> progress?.invoke(1.0)
        NetworkTask.Plain,
        is NetworkTask.Body -> Unit
    }
}
```

- [x] **Step 2: Run focused pipeline tests to verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.upload data emits terminal progress only after decoder succeeds' --tests 'com.mavio.network.NetworkPipelineTest.upload data decoder failure does not emit terminal progress'
```

Expected: both tests pass.

### Task 3: Stop Transport From Emitting Terminal Completion

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [x] **Step 1: Update transport progress tests to express intermediate-only behavior**

In `OkHttpTransportTest`, rename:

```kotlin
fun `upload data sends exact body and reports monotonic progress ending at one`()
```

to:

```kotlin
fun `upload data sends exact body and reports monotonic intermediate progress below one`()
```

Change the assertions:

```kotlin
assertTrue(progress.all { it.isFinite() && it in 0.0..1.0 })
assertEquals(1.0, progress.last())
assertTrue(progress.zipWithNext().all { (left, right) -> right > left })
```

to:

```kotlin
assertTrue(progress.all { it.isFinite() && it in 0.0..<1.0 })
assertFalse(1.0 in progress)
assertTrue(progress.zipWithNext().all { (left, right) -> right > left })
```

Rename:

```kotlin
fun `terminal upload progress is emitted after response completion wins cancellation race`()
```

to:

```kotlin
fun `transport upload completion does not emit terminal progress after response completion`()
```

Change its final assertion:

```kotlin
assertEquals(1.0, progress.last())
```

to:

```kotlin
assertFalse(1.0 in progress)
```

- [x] **Step 2: Run focused transport tests to verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.upload data sends exact body and reports monotonic intermediate progress below one' --tests 'com.mavio.network.OkHttpTransportTest.transport upload completion does not emit terminal progress after response completion'
```

Expected: both fail while transport still calls `finish()`.

- [x] **Step 3: Remove transport-side finish emission**

In `OkHttpNetworkTransport`, simplify `resumeSuccessfulAttempt` from:

```kotlin
private fun resumeSuccessfulAttempt(result: HttpAttemptResult, shouldFinishUpload: Boolean) {
    ...
    if (shouldFinishUpload) {
        uploadProgressBody.get()?.finish()
    }
}
```

to:

```kotlin
private fun resumeSuccessfulAttempt(result: HttpAttemptResult) {
    ...
}
```

Update all call sites:

```kotlin
resumeSuccessfulAttempt(HttpAttemptResult.FollowRedirect(target))
resumeSuccessfulAttempt(HttpAttemptResult.Collected(collected))
```

Remove `fun finish()` from `UploadProgressRequestBody` and from its private `UploadProgressReporter` if no callers remain.

- [x] **Step 4: Run focused transport tests to verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.upload data sends exact body and reports monotonic intermediate progress below one' --tests 'com.mavio.network.OkHttpTransportTest.transport upload completion does not emit terminal progress after response completion'
```

Expected: both pass.

### Task 4: Verify Existing Failure Guarantees And Full Android Network Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-01-android-upload-terminal-progress-parity.md`

- [x] **Step 1: Run existing focused upload progress tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*NetworkPipelineTest*upload*progress*' --tests '*OkHttpTransportTest*upload*progress*'
```

Expected: all matching tests pass.

- [x] **Step 2: Run full Android network module tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

Expected: `BUILD SUCCESSFUL`.

- [x] **Step 3: Update issue completion notes**

In `docs/superpowers/issues/2026-07-01-android-upload-terminal-progress-parity.md`, change:

```markdown
Status: ready-for-agent
```

to:

```markdown
Status: complete
```

Check every acceptance criterion and add verification evidence.

- [x] **Step 4: Whitespace and status checks**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git diff --check
git status --short
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git diff --check
git status --short
```

Expected: diff check passes. Status only includes intended Android network files and the iOS issue file, plus pre-existing unrelated dirty files.

- [x] **Step 5: Commit in the relevant repositories**

Commit Android nested repo changes first:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git add src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt src/main/kotlin/com/mavio/network/session/UploadProgressRequestBody.kt src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt
git commit -m "fix: align android upload terminal progress"
```

Then commit the iOS issue documentation:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add docs/superpowers/issues/2026-07-01-android-upload-terminal-progress-parity.md
git commit -m "docs: close android upload progress parity issue"
```

Do not stage unrelated 7/1 backend contract sync files.
