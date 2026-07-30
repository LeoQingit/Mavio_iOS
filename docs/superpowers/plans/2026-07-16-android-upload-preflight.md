# Android API 26 Upload Preflight Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace Android replay-snapshot marker calls that are unavailable on API 26 with explicit UTF-8 byte I/O, and reject upload-file preflight failures, especially expected-size mismatch, before progress `0.0` or transport admission.

**Architecture:** Keep the replay snapshot protocol and file-backed request body unchanged. Make the two marker substitutions in `UploadFileReplayGuard`, expand the existing pipeline pre-progress check into the complete upload-file preflight, and retain OkHttp's private validation as a second defense against direct transport use and filesystem changes after logical preflight.

**Tech Stack:** Kotlin 2.2/JVM 17, Android minSdk 26, Java NIO, coroutines, JUnit 5, AndroidX instrumentation, Gradle 9.2.1.

## Global Constraints

- Baselines are Android root `3df06eb34284edc5d7b960b012d6958cac7b67ba` and nested `mavio-network` `a047ce72b4ee147a2b4ae0e19a3be39b6780a4e8`.
- Replace only replay marker `Files.writeString/readString`; do not add NIO core-library desugaring.
- Marker bytes and decoding are explicitly UTF-8 through `Charsets.UTF_8`.
- File existence, regular-file status, readability, and supplied expected size are validated before progress `0.0` and before `NetworkTransport.execute`.
- Preserve request-activity checks before filesystem work and after retry-boundary suspension.
- Preserve the replay snapshot protocol, 2 GiB admission limit, file-backed request body, progress terminal ownership, retry behavior, and OkHttp's transport-level validation.

**Integrated registry counts:** This plan runs after Android transport Task 3.
Task 1 sets the Android network exact count to `109`; Task 2 sets it to `111`.
- Do not change public APIs, iOS production, GitHub configuration, or any binding exclusion in the approved batch design.
- Add every new nested JVM sentinel to `requiredNetworkTests` and its exact `NetworkGradleSmokeTest` mirror in the same task.
- If no API-26 emulator/device is available, report the instrumentation gate as unavailable; do not represent assembly or a newer-API run as API-26 runtime proof.
- Tasks 1 and 2 are RED preparation for the single nested behavior slice closed
  by Task 3. Task 3 records GREEN and an explicit REFACTOR-or-no-refactor
  decision before any implementation commit.
- After Task 3 use nested explicit-path commit -> independent nested review ->
  parent explicit gitlink commit -> independent parent review. Task 4 then uses
  its own parent explicit-path commit/review; validators and integrated gates are
  serialized.
- Review artifact paths beginning `.superpowers/sdd/reviews/` are rooted at
  `/Users/leoqin/Developer/Mavio/mavio_ios`.

---

## Exact File Map

### Nested Android network repository

Root: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`

- Modify `src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt:406-460`: replace the existence-only helper with complete pre-progress upload-file validation.
- Modify `src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt:1264-1270`: write the active owner token with `Files.write` and UTF-8 bytes.
- Modify `src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt:1386-1392`: read the active owner token with `Files.readAllBytes` and UTF-8 decoding.
- Modify `src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt:2886-2915`: add deterministic directory and expected-size preflight regressions beside the existing deleted-file regression.
- Modify `src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt:730-801`: add an API-26 marker API source contract.
- Modify `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt:11-54`: strengthen the required source-order check to cover the complete preflight before initial progress.
- Modify `src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt:441-565`:
  mirror the new required identities and advance the controller count from
  `108` to `111`.
- Modify `build.gradle.kts:71-172`: register two new `NetworkPipelineTest` identities and one new `SourceContractAuditTest` identity.
- Do not modify `src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`; its `validateUploadFile` at lines 743-761 remains the transport-level recheck.
- Do not modify `src/main/kotlin/com/mavio/network/core/NetworkTask.kt`; `UploadOptions.expectedFileSize` remains nullable and public behavior is unchanged.

### Android parent repository

Root: `/Users/leoqin/Developer/Mavio/mavio_android`

- Create `mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/UploadSnapshotApi26InstrumentedTest.kt`: exercise stale-marker reading, marker writing, and expected-size rejection on a packaged Android runtime without network transport.
- Modify only the `mavio-network` gitlink after the nested commit.
- No change is needed in `mavio-android-test-host/build.gradle.kts`; it already has `minSdk = 26`, AndroidX test dependencies, coroutines-test, and dependencies on `:mavio-network`.
- Do not modify `.github/**`, `Scripts/**`, dependency locks, or desugaring configuration.

---

### Task 1: Add The API-26 Marker Source RED

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`

**Interfaces:**
- Consumes: production source lookup through `productionSourceText(path: String): String`.
- Produces: required test identity `com.mavio.network.SourceContractAuditTest.replay snapshot markers use API 26 compatible UTF 8 byte APIs()`.

- [ ] **Step 1: Add the failing source-contract test**

Add this test to `SourceContractAuditTest` near the existing API-26 path-factory audit:

```kotlin
@Test
fun `replay snapshot markers use API 26 compatible UTF 8 byte APIs`() {
    val source = productionSourceText(
        "src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt"
    )
    val unsupportedStringMethods = Regex(
        """Files\s*\.\s*(?:readString|writeString)\s*\("""
    )
    val utf8MarkerWrite = Regex(
        """Files\s*\.\s*write\s*\(\s*ownedSnapshotDirectory\s*\.\s*resolve\s*\(\s*ACTIVE_MARKER_NAME\s*\)\s*,\s*ACTIVE_SNAPSHOT_OWNER_TOKEN\s*\.\s*toByteArray\s*\(\s*Charsets\s*\.\s*UTF_8\s*\)\s*\)"""
    )
    val utf8MarkerRead = Regex(
        """String\s*\(\s*Files\s*\.\s*readAllBytes\s*\(\s*path\s*\.\s*resolve\s*\(\s*ACTIVE_MARKER_NAME\s*\)\s*\)\s*,\s*Charsets\s*\.\s*UTF_8\s*\)"""
    )

    assertFalse(
        unsupportedStringMethods.containsMatchIn(source),
        "Replay snapshot markers must not link Files.readString/writeString below Android 36.1"
    )
    assertTrue(utf8MarkerWrite.containsMatchIn(source))
    assertTrue(utf8MarkerRead.containsMatchIn(source))
}
```

- [ ] **Step 2: Register and exactly mirror the sentinel before production changes**

In `build.gradle.kts`, append the new identity to the existing `SourceContractAuditTest` set:

```kotlin
"com.mavio.network.SourceContractAuditTest" to linkedSetOf(
    "production sources use API 26 compatible path factories()",
    "replay snapshot markers use API 26 compatible UTF 8 byte APIs()"
),
```

In `NetworkGradleSmokeTest.ExpectedRequiredTestGroups`, add the Task 1 identity
and change `ExpectedRequiredIdentityCount` from `108` to `109`; Task 2 advances
it to `111` when its two behavioral sentinels are added.

- [ ] **Step 3: Run RED and confirm the failure is discriminating**

Run from `/Users/leoqin/Developer/Mavio/mavio_android`:

```bash
./gradlew :mavio-network:test \
  --tests 'com.mavio.network.SourceContractAuditTest.replay snapshot markers use API 26 compatible UTF 8 byte APIs' \
  --rerun-tasks
```

Expected: FAIL because `EndpointPipeline.kt` still contains `Files.writeString` and `Files.readString`; the failure must not be compilation, discovery, or fixture setup.

---

### Task 2: Add Complete Preflight Behavioral REDs

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`

**Interfaces:**
- Consumes: `NetworkTask.UploadFile`, `UploadOptions.expectedFileSize`, `ScriptedTransport.requests`, and `MonotonicUploadProgress` through `EndpointPipeline.send`.
- Produces: exact required identities `non regular upload file fails before transport without progress()` and `expected size mismatch fails before transport without progress()`.

- [ ] **Step 1: Add a RED for regular-file status before progress**

Add beside `deleted upload file fails before transport without progress`:

```kotlin
@Test
fun `non regular upload file fails before transport without progress`() = runTest {
    val uploadDirectory = Files.createTempDirectory("mavio-directory-upload-")
    val transport = ScriptedTransport(response(statusCode = 200))
    val progress = CopyOnWriteArrayList<Double>()

    try {
        val error = assertFailsWith<NetworkError.InvalidRequest> {
            pipeline(
                transport = transport,
                retrySleeper = {},
                logicalTimeout = 60.seconds
            ).send(
                endpoint(
                    method = HttpMethod.Post,
                    task = NetworkTask.UploadFile(uploadDirectory.toString()),
                    replayPolicy = EndpointReplayPolicy.Never,
                    transportRetryPolicy = EndpointTransportRetryPolicy.Disabled
                ),
                progress::add
            )
        }

        assertEquals("Upload file must be a regular file.", error.reason)
        assertTrue(progress.isEmpty())
        assertTrue(transport.requests.isEmpty())
    } finally {
        uploadDirectory.toFile().deleteRecursively()
    }
}
```

- [ ] **Step 2: Add the decisive expected-size RED**

```kotlin
@Test
fun `expected size mismatch fails before transport without progress`() = runTest {
    val uploadFile = Files.createTempFile("mavio-size-preflight-", ".bin")
    Files.write(uploadFile, byteArrayOf(1, 2, 3))
    val transport = ScriptedTransport(response(statusCode = 200))
    val progress = CopyOnWriteArrayList<Double>()

    try {
        val error = assertFailsWith<NetworkError.InvalidRequest> {
            pipeline(
                transport = transport,
                retrySleeper = {},
                logicalTimeout = 60.seconds
            ).send(
                endpoint(
                    method = HttpMethod.Post,
                    task = NetworkTask.UploadFile(
                        uploadFile.toString(),
                        UploadOptions(expectedFileSize = 4)
                    ),
                    replayPolicy = EndpointReplayPolicy.Never,
                    transportRetryPolicy = EndpointTransportRetryPolicy.Disabled
                ),
                progress::add
            )
        }

        assertEquals("Upload file size changed before send.", error.reason)
        assertTrue(progress.isEmpty())
        assertTrue(transport.requests.isEmpty())
    } finally {
        Files.deleteIfExists(uploadFile)
    }
}
```

- [ ] **Step 3: Strengthen the already-required source-order test**

Replace the body of `upload preflight rechecks request activity after retry boundary` with checks for the full helper and its placement:

```kotlin
val source = sourceText(
    "mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt"
)
val transportBlock = source.blockStartingAt("private suspend fun executeTransport(")
val boundaryIndex = transportBlock.indexOf("progressReporter.throwIfFailedAtLogicalBoundary()")
val activityCheckIndex = transportBlock.indexOf("ensureRequestActive()", boundaryIndex + 1)
val preflightIndex = transportBlock.indexOf("validateUploadFileBeforeProgress(prepared.task)")
val initialProgressIndex = transportBlock.indexOf("emitInitialUploadProgressIfNeeded(")
val preflightBlock = source.blockStartingAt("private fun validateUploadFileBeforeProgress(")

assertTrue(boundaryIndex >= 0)
assertTrue(activityCheckIndex in (boundaryIndex + 1)..<preflightIndex)
assertTrue(preflightIndex < initialProgressIndex)
assertTrue(preflightBlock.contains("Files.exists(path)"))
assertTrue(preflightBlock.contains("Files.isRegularFile(path)"))
assertTrue(preflightBlock.contains("Files.isReadable(path)"))
assertTrue(preflightBlock.contains("Files.size(path)"))
assertTrue(preflightBlock.contains("uploadFile.options.expectedFileSize"))
```

This source-order sentinel is the deterministic guard for readability; do not add a permission-bit test whose result changes under root, Windows, or differing filesystem ACL semantics.

- [ ] **Step 4: Register and mirror both behavioral sentinels**

Append both names to the `NetworkPipelineTest` set in `build.gradle.kts` and to the matching `ExpectedRequiredTestGroups` list in `NetworkGradleSmokeTest`. With Task 1's source sentinel, set:

```kotlin
const val ExpectedRequiredIdentityCount = 111
```

- [ ] **Step 5: Run RED and inspect all three failure signals**

```bash
./gradlew :mavio-network:test \
  --tests 'com.mavio.network.NetworkPipelineTest.non regular upload file fails before transport without progress' \
  --tests 'com.mavio.network.NetworkPipelineTest.expected size mismatch fails before transport without progress' \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.upload preflight rechecks request activity after retry boundary' \
  --rerun-tasks
```

Expected on the baseline:

- Both behavioral tests fail because `ScriptedTransport` is reached after progress `0.0` instead of a pipeline preflight error.
- The source-order test fails because `validateUploadFileBeforeProgress` does not exist and the current helper checks existence only.
- No test may fail because it was not discovered.

---

### Task 3: Implement The Minimal Marker And Preflight GREEN

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`

**Interfaces:**
- Consumes: `NetworkTask.UploadFile.path`, `UploadOptions.expectedFileSize`, `Files` API-26 methods, and `Charsets.UTF_8`.
- Produces: unchanged snapshot marker content and a private `validateUploadFileBeforeProgress(task: NetworkTask)` boundary.

- [ ] **Step 1: Replace only the active marker writer**

```kotlin
Files.write(
    ownedSnapshotDirectory.resolve(ACTIVE_MARKER_NAME),
    ACTIVE_SNAPSHOT_OWNER_TOKEN.toByteArray(Charsets.UTF_8)
)
```

Do not change the empty ownership marker write, snapshot copy order, cleanup, or budget reservation.

- [ ] **Step 2: Replace only the active marker reader**

```kotlin
String(
    Files.readAllBytes(path.resolve(ACTIVE_MARKER_NAME)),
    Charsets.UTF_8
) == ACTIVE_SNAPSHOT_OWNER_TOKEN &&
    activeSnapshotDirectories.contains(path)
```

Keep the existing `try/catch (Exception)` and current-process registration check.

- [ ] **Step 3: Expand and rename the pre-progress helper**

Change the call in `executeTransport` to `validateUploadFileBeforeProgress(prepared.task)`, still after the post-retry `ensureRequestActive()` and before `emitInitialUploadProgressIfNeeded`.

Use this implementation:

```kotlin
private fun validateUploadFileBeforeProgress(task: NetworkTask) {
    val uploadFile = task as? NetworkTask.UploadFile ?: return
    val path = Paths.get(uploadFile.path)
    if (!Files.exists(path)) {
        throw NetworkError.FileNotFound(path.toString())
    }
    if (!Files.isRegularFile(path)) {
        throw NetworkError.InvalidRequest("Upload file must be a regular file.")
    }
    if (!Files.isReadable(path)) {
        throw NetworkError.InvalidRequest("Upload file content is unavailable.")
    }

    val expectedFileSize = uploadFile.options.expectedFileSize ?: return
    val actualFileSize = try {
        Files.size(path)
    } catch (error: Exception) {
        throw NetworkError.InvalidRequest("Upload file size is unavailable.")
    }
    if (actualFileSize != expectedFileSize) {
        throw NetworkError.InvalidRequest("Upload file size changed before send.")
    }
}
```

The helper intentionally does not remove or call OkHttp's private validator. The second check is needed for direct transport callers and changes between logical preflight and request-body creation.

- [ ] **Step 4: Run the new tests GREEN**

```bash
./gradlew :mavio-network:test \
  --tests 'com.mavio.network.SourceContractAuditTest.replay snapshot markers use API 26 compatible UTF 8 byte APIs' \
  --tests 'com.mavio.network.NetworkPipelineTest.non regular upload file fails before transport without progress' \
  --tests 'com.mavio.network.NetworkPipelineTest.expected size mismatch fails before transport without progress' \
  --tests 'com.mavio.network.NetworkGradleSmokeTest.upload preflight rechecks request activity after retry boundary' \
  --rerun-tasks
```

Expected: all four pass.

- [ ] **Step 5: Run neighboring snapshot and direct-transport controls**

```bash
./gradlew :mavio-network:test \
  --tests 'com.mavio.network.NetworkPipelineTest.deleted upload file fails before transport without progress' \
  --tests 'com.mavio.network.NetworkPipelineTest.replay safe upload file HTTP 503 retry preserves real transport snapshot payload' \
  --tests 'com.mavio.network.NetworkPipelineTest.upload file replay guard cleans stale active snapshot files from previous processes before capture' \
  --tests 'com.mavio.network.NetworkPipelineTest.upload file replay guard cleans stale same process active marker when not registered' \
  --tests 'com.mavio.network.OkHttpTransportTest.upload file sends exact contents and validates expected size before request' \
  --tests 'com.mavio.network.OkHttpTransportTest.missing upload file throws before request starts' \
  --rerun-tasks
```

Expected: all pass, proving snapshot semantics and the transport-level defense remain intact.

- [ ] **Step 6: Record the REFACTOR decision and rerun the behavior slice**

Refactor only the private preflight helper or marker encoding when it reduces
duplication without changing ordering, replay snapshots, or the OkHttp recheck.
Otherwise record `no refactor needed`. Rerun Task 1 RED/GREEN, Task 2 RED/GREEN,
and both Task 3 neighbor commands after the decision.

- [ ] **Step 7: Commit and independently review nested then parent gitlink**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network add \
  build.gradle.kts \
  src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt \
  src/test/kotlin/com/mavio/network/NetworkGradleSmokeTest.kt \
  src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt \
  src/test/kotlin/com/mavio/network/SourceContractAuditTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --cached --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network commit \
  -m 'fix: validate Android upload preflight'
```

Require `CLEAN` independent nested review at
`.superpowers/sdd/reviews/android-upload-task-3-nested.md`. Then:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-network
test "$(git -C /Users/leoqin/Developer/Mavio/mavio_android diff --cached --name-only)" = 'mavio-network'
git -C /Users/leoqin/Developer/Mavio/mavio_android commit \
  -m 'chore: advance Android upload preflight'
```

Require a different independent parent review at
`.superpowers/sdd/reviews/android-upload-task-3-parent.md`; it must prove the
gitlink equals the reviewed nested SHA and is the only parent path before Task 4.

---

### Task 4: Add Packaged API-26 Runtime Coverage

**Files:**
- Create: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/UploadSnapshotApi26InstrumentedTest.kt`

**Interfaces:**
- Consumes: only public `mavio-network` APIs plus Android/JDK APIs available at minSdk 26.
- Produces: instrumentation identity `com.mavio.androidtest.UploadSnapshotApi26InstrumentedTest#replaySnapshotMarkersAndExpectedSizePreflightRunOnAndroid()`.

- [ ] **Step 1: Add one runtime-discriminating instrumentation test**

Create the file with this structure:

```kotlin
package com.mavio.androidtest

import android.os.Build
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.mavio.network.core.Endpoint
import com.mavio.network.core.EndpointReplayPolicy
import com.mavio.network.core.EndpointTransportRetryPolicy
import com.mavio.network.core.HttpMethod
import com.mavio.network.core.MavioAuthPolicy
import com.mavio.network.core.MavioPath
import com.mavio.network.core.NetworkClient
import com.mavio.network.core.NetworkDestination
import com.mavio.network.core.NetworkError
import com.mavio.network.core.NetworkTask
import com.mavio.network.core.ResponseDecoder
import com.mavio.network.core.UploadOptions
import com.mavio.network.support.NetworkEnvironment
import com.mavio.network.support.StaticDeviceInfoProvider
import java.net.URI
import java.nio.file.Files
import java.nio.file.Paths
import java.nio.file.attribute.FileTime
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class UploadSnapshotApi26InstrumentedTest {
    @Test
    fun replaySnapshotMarkersAndExpectedSizePreflightRunOnAndroid() = runTest {
        assertTrue(Build.VERSION.SDK_INT >= 26)
        val snapshotRoot = Paths.get(
            System.getProperty("java.io.tmpdir"),
            "mavio-upload-replay-snapshots"
        )
        Files.createDirectories(snapshotRoot)
        val staleDirectory = Files.createTempDirectory(snapshotRoot, "snapshot-")
        val ownedMarker = staleDirectory.resolve(".mavio-owned-upload-replay-snapshot")
        val activeMarker = staleDirectory.resolve(".mavio-active-upload-replay-snapshot")
        val staleBody = staleDirectory.resolve("body.snapshot")
        Files.write(ownedMarker, ByteArray(0))
        Files.write(activeMarker, "different-process".toByteArray(Charsets.UTF_8))
        Files.write(staleBody, byteArrayOf(9))
        val staleTime = FileTime.fromMillis(System.currentTimeMillis() - 48L * 60L * 60L * 1000L)
        listOf(ownedMarker, activeMarker, staleBody, staleDirectory).forEach { path ->
            Files.setLastModifiedTime(path, staleTime)
        }

        val uploadFile = Files.createTempFile("mavio-api26-upload-", ".bin")
        Files.write(uploadFile, byteArrayOf(1, 2, 3))
        val progress = CopyOnWriteArrayList<Double>()
        val client = NetworkClient(
            environment = NetworkEnvironment(URI("https://api.mavio.test")),
            deviceInfo = StaticDeviceInfoProvider(
                appCode = "mavio-api26-test",
                appVersion = "1",
                appPlatform = "Android",
                appPlatformVersion = Build.VERSION.RELEASE ?: "unknown"
            )
        )

        try {
            val error = try {
                client.send(
                    Endpoint(
                        destination = NetworkDestination.Mavio(
                            MavioPath.static("/instrumented/upload"),
                            MavioAuthPolicy.None
                        ),
                        method = HttpMethod.Post,
                        task = NetworkTask.UploadFile(
                            uploadFile.toString(),
                            UploadOptions(expectedFileSize = 4)
                        ),
                        responseDecoder = ResponseDecoder.empty(),
                        replayPolicy = EndpointReplayPolicy.ReplaySafe,
                        transportRetryPolicy = EndpointTransportRetryPolicy.RetryTransientFailures
                    ),
                    progress::add
                )
                throw AssertionError("Expected upload preflight rejection")
            } catch (error: NetworkError.InvalidRequest) {
                error
            }

            assertEquals("Upload file size changed before send.", error.reason)
            assertTrue(progress.isEmpty())
            assertFalse(Files.exists(staleDirectory))
        } finally {
            client.close()
            staleDirectory.toFile().deleteRecursively()
            Files.deleteIfExists(uploadFile)
        }
    }
}
```

Why this is discriminating:

- Stale cleanup must call the production marker reader.
- Replay snapshot capture must call the production marker writer.
- The mismatched expected size terminates locally, so the test needs no backend or network transport.
- On API 26, baseline code fails with `NoSuchMethodError`; fixed code returns the expected `InvalidRequest` with no progress.

- [ ] **Step 2: Assemble the packaged test APK**

```bash
./gradlew :mavio-android-test-host:assembleDebugAndroidTest
```

Expected: `BUILD SUCCESSFUL`. This proves packaging only, not API-26 runtime compatibility.

- [ ] **Step 3: Run on an API-26 emulator/device when available**

First prove the selected device API:

```bash
adb shell getprop ro.build.version.sdk
```

Expected: exactly `26`.

Then run only the sentinel, with only that API-26 device attached:

```bash
./gradlew :mavio-android-test-host:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.mavio.androidtest.UploadSnapshotApi26InstrumentedTest
```

Expected: one test passes with zero failures. If no API-26 runtime is available, record this command as unavailable and continue with source, DEX, and JVM evidence without calling it passed.

- [ ] **Step 4: Commit and independently review the parent instrumentation control**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add \
  mavio-android-test-host/src/androidTest/kotlin/com/mavio/androidtest/UploadSnapshotApi26InstrumentedTest.kt
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --cached --check
git -C /Users/leoqin/Developer/Mavio/mavio_android commit \
  -m 'test: verify API 26 upload snapshots'
```

Require independent parent review at
`.superpowers/sdd/reviews/android-upload-task-4-parent.md`; it must confirm the
single parent file, API-26 discrimination, and explicit unavailable reporting.

---

### Task 5: Verify Required Inventory, Bytecode, And Full Android Gates

**Files:**
- Verify only; no new production files.

**Interfaces:**
- Consumes: three new required JVM identities and one instrumentation identity.
- Produces: exact local verification evidence and nested/parent integration order.

- [ ] **Step 1: Prove the exact required task executes all 111 identities**

```bash
./gradlew :mavio-network:requiredNetworkTests --rerun-tasks
```

Expected: success with no failed, skipped, missing, or `NO-SOURCE` required
identity; `NetworkGradleSmokeTest` reports exact registry/mirror equality at
`111`.

- [ ] **Step 2: Run nested unfiltered tests and check**

```bash
./gradlew :mavio-network:test :mavio-network:check --rerun-tasks
```

Expected: success, including coverage verification and required-test execution.

- [ ] **Step 3: Run the app-networking neighbor suite**

```bash
./gradlew :mavio-app-networking:test :mavio-app-networking:check --rerun-tasks
```

Expected: success; Gemini upload endpoint expected-size wiring remains unchanged.

- [ ] **Step 4: Prove production sources contain no unsupported marker conveniences**

```bash
rg -n 'Files\s*\.\s*(readString|writeString)\s*\(' \
  --glob '*/src/main/**/*.kt' \
  --glob '*/src/main/**/*.java' \
  /Users/leoqin/Developer/Mavio/mavio_android
```

Expected: no output and `rg` exit status `1`.

- [ ] **Step 5: Inspect packaged DEX when Android SDK tooling is available**

After `assembleDebugAndroidTest`, inspect:

```bash
APK=/Users/leoqin/Developer/Mavio/mavio_android/mavio-android-test-host/build/outputs/apk/androidTest/debug/mavio-android-test-host-debug-androidTest.apk
DEX_DUMP=/Users/leoqin/Developer/Mavio/mavio_ios/.superpowers/sdd/runtime-remediation-artifacts/upload-api26-dex-packages.txt
mkdir -p "$(dirname "$DEX_DUMP")"
"${ANDROID_HOME}/cmdline-tools/latest/bin/apkanalyzer" dex packages "$APK" > "$DEX_DUMP"
test -s "$DEX_DUMP"
if rg -n 'java\.nio\.file\.Files.*(readString|writeString)' "$DEX_DUMP"; then
  printf 'forbidden java.nio.file.Files string convenience reference in packaged DEX\n' >&2
  exit 1
fi
```

Expected: `apkanalyzer` exits 0, the artifact is non-empty, `rg` finds no
`java.nio.file.Files.readString/writeString` method reference, and the assertion exits 0. If
`apkanalyzer` is unavailable, record this gate as unavailable; do not substitute
the source audit for DEX proof.

- [ ] **Step 6: Run the repository-level Android gate used by the iOS coordinator**

From `/Users/leoqin/Developer/Mavio/mavio_ios`:

```bash
MAVIO_SKIP_IOS=1 \
MAVIO_ANDROID_REPO=/Users/leoqin/Developer/Mavio/mavio_android \
Scripts/run-network-unit-tests.sh
```

Expected: `Android JVM network tests PASS`. This is a local Android gate, not API-26 instrumentation proof.

- [ ] **Step 7: Review the committed repository boundaries**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
```

Expected nested and parent worktrees are clean; the parent gitlink equals the
reviewed Task 3 nested SHA; Task 3 nested/parent and Task 4 parent review
artifacts all say `CLEAN`. Do not stage or commit any iOS file for this
Android-only implementation slice.

---

## Self-Review Checklist

- Spec coverage: API-26 writer, API-26 reader, explicit UTF-8, existence, regular-file status, readability, supplied expected-size comparison, no progress on preflight failure, no transport admission, retained OkHttp recheck, required inventory updates, and optional API-26 runtime proof are each mapped above.
- Type consistency: production remains `NetworkTask.UploadFile(path: String, options: UploadOptions)` and `expectedFileSize: Long?`; no public signature changes.
- Ordering consistency: retry-boundary failure check -> request activity check -> complete file preflight -> initial progress -> request activity check -> transport.
- Governance consistency: this plan moves the controller boundary from `108`
  to `111`, matching exactly three new nested JVM identities; batch final remains
  `114` after Guardrails Task 8.
- Scope consistency: no iOS production, Gradle desugaring, dependency, GitHub, URL defense, replay-policy, or growing-file behavior change.
- Placeholder scan: complete; every task has exact files, code, commands, and expected outcomes.
