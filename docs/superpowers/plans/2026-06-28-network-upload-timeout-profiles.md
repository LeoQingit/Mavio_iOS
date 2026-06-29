# Network Upload Timeout Profiles Implementation Plan

> Implemented. Retained as execution history; do not execute unchecked steps directly. Current runtime truth is source/tests plus `docs/superpowers/issues/2026-06-28-android-network-call-timeout-operability.md`. True background-transfer semantics remain a separate documentation issue: `docs/superpowers/issues/2026-06-29-network-upload-optimized-background-session-docs.md`.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add finite upload timeout profiles on iOS and Android, then explicitly route production GCS/Gemini upload endpoints to 600s or 3600s profiles.

**Architecture:** Keep timeout selection upload-specific by adding a profile to `UploadOptions`. iOS maps non-standard profiles to existing `SessionConfiguration` presets and executes those uploads through a profile-specific managed URLSession. Android maps profiles to finite `NetworkSessionConfiguration` values and applies the selected profile to the OkHttp call timeout for upload calls.

**Tech Stack:** Swift Package `MavioNetwork`, iOS app request factories, Kotlin/JVM `mavio-network`, Android app networking request factories, XCTest, JUnit/Kotlin test, MockWebServer.

---

## File Structure

## Repository Boundaries

- `Packages/MavioNetwork` is its own git repository nested inside the iOS root. Source/test edits under that directory must be committed from `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork`.
- `mavio-network` is its own git repository nested inside the Android root. Source/test edits under that directory must be committed from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network`.
- The iOS root repository records app request changes, docs, and the `Packages/MavioNetwork` submodule pointer.
- The Android root repository records app networking changes and the `mavio-network` submodule pointer.
- Do not stage unrelated existing untracked docs such as `docs/MavioNetworkRequestArchitecture.*` or `docs/network-architecture/`.

- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift`
  - Add `UploadTimeoutProfile`.
  - Add `timeoutProfile` to `UploadOptions`.
  - Preserve existing initializers and `Equatable`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
  - Route non-standard upload profiles through a profile-specific `URLSessionNetworkSession`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GCSRequests.swift`
  - Wire check-range upload probe to `.uploadOptimized`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GeminiUploadRequests.swift`
  - Wire direct upload data/file to `.largeFileUploadOptimized`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
  - Add iOS `UploadOptions` and profile routing tests.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
  - Add endpoint wiring assertions.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkTask.kt`
  - Add `UploadTimeoutProfile`.
  - Add `timeoutProfile` to `UploadOptions`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkSessionConfiguration.kt`
  - Add named upload configuration helpers.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
  - Apply per-upload profile timeout to the OkHttp `Call.timeout()`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GCSRequests.kt`
  - Wire check-range upload probe to `UploadOptimized`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`
  - Wire direct upload data/file to `LargeFileUploadOptimized`.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
  - Add Android profile model/runtime tests.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GCSRequestsTest.kt`
  - Add Android GCS wiring assertion.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`
  - Add Android Gemini wiring assertions.
- Modify `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-28-android-network-call-timeout-operability.md`
  - Add follow-up completion note after implementation.

## Task 1: iOS Upload Timeout Profile Model

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift`

- [ ] **Step 1: Write the failing iOS model test**

Add this test near the existing `UploadOptions` tests in `NetworkPipelineTests.swift`:

```swift
func testUploadOptionsCarriesTimeoutProfileWithoutBreakingExistingInitializers() {
    let queue = DispatchQueue(label: "com.mavio.tests.upload-timeout-profile")

    XCTAssertEqual(UploadOptions.standard.timeoutProfile, .standard)
    XCTAssertEqual(UploadOptions(progressCallbackQueue: queue).timeoutProfile, .standard)
    XCTAssertEqual(
        UploadOptions(progressCallbackQueue: queue, expectedFileSize: 42).timeoutProfile,
        .standard
    )

    let optimized = UploadOptions(timeoutProfile: .uploadOptimized)
    XCTAssertNil(optimized.progressCallbackQueue)
    XCTAssertNil(optimized.expectedFileSize)
    XCTAssertEqual(optimized.timeoutProfile, .uploadOptimized)

    let large = UploadOptions(
        progressCallbackQueue: queue,
        expectedFileSize: 42,
        timeoutProfile: .largeFileUploadOptimized
    )
    XCTAssertTrue(large.progressCallbackQueue === queue)
    XCTAssertEqual(large.expectedFileSize, 42)
    XCTAssertEqual(large.timeoutProfile, .largeFileUploadOptimized)
}
```

- [ ] **Step 2: Run the failing iOS model test**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadOptionsCarriesTimeoutProfileWithoutBreakingExistingInitializers
```

Expected: FAIL because `UploadTimeoutProfile` and `UploadOptions.timeoutProfile` do not exist.

- [ ] **Step 3: Implement the iOS model**

In `NetworkTask.swift`, replace the `UploadOptions` definition with:

```swift
public enum UploadTimeoutProfile: Sendable, Equatable {
    case standard
    case uploadOptimized
    case largeFileUploadOptimized

    var sessionConfiguration: SessionConfiguration? {
        switch self {
        case .standard:
            return nil
        case .uploadOptimized:
            return .uploadOptimized
        case .largeFileUploadOptimized:
            return .largeFileUploadOptimized
        }
    }
}

public struct UploadOptions: Sendable, Equatable {
    public let progressCallbackQueue: DispatchQueue?
    public let expectedFileSize: Int64?
    public let timeoutProfile: UploadTimeoutProfile

    public static let standard = UploadOptions()

    public init(
        progressCallbackQueue: DispatchQueue? = nil,
        timeoutProfile: UploadTimeoutProfile = .standard
    ) {
        self.progressCallbackQueue = progressCallbackQueue
        self.expectedFileSize = nil
        self.timeoutProfile = timeoutProfile
    }

    public init(
        progressCallbackQueue: DispatchQueue? = nil,
        expectedFileSize: Int64?,
        timeoutProfile: UploadTimeoutProfile = .standard
    ) {
        self.progressCallbackQueue = progressCallbackQueue
        self.expectedFileSize = expectedFileSize
        self.timeoutProfile = timeoutProfile
    }

    public static func == (lhs: UploadOptions, rhs: UploadOptions) -> Bool {
        lhs.progressCallbackQueue === rhs.progressCallbackQueue &&
            lhs.expectedFileSize == rhs.expectedFileSize &&
            lhs.timeoutProfile == rhs.timeoutProfile
    }
}
```

- [ ] **Step 4: Run the iOS model test green**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadOptionsCarriesTimeoutProfileWithoutBreakingExistingInitializers
```

Expected: PASS.

- [ ] **Step 5: Commit Task 1**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
git add Sources/MavioNetwork/Core/NetworkTask.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "feat: add ios upload timeout profiles"
```

## Task 2: iOS Production Endpoint Wiring

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GCSRequests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GeminiUploadRequests.swift`

- [ ] **Step 1: Write the failing iOS GCS wiring test**

Add this test after `testGCSCheckRangeEndpointUsesExternalDestinationAndParsesPermanentRedirectRange`:

```swift
func testGCSCheckRangeEndpointUsesUploadOptimizedTimeoutProfile() throws {
    let endpoint = try GCSEndpoints.checkUploadRange(
        url: URL(string: "https://storage.googleapis.com/upload/session")!,
        size: 42
    )

    guard case .uploadData(_, let options) = endpoint.task else {
        XCTFail("GCS check-range must use uploadData")
        return
    }

    XCTAssertEqual(options.timeoutProfile, .uploadOptimized)
}
```

- [ ] **Step 2: Run the failing iOS GCS wiring test**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests/testGCSCheckRangeEndpointUsesUploadOptimizedTimeoutProfile
```

Expected: FAIL because GCS still uses default upload options.

- [ ] **Step 3: Wire iOS GCS to the 600s profile**

In `GCSRequests.swift`, change:

```swift
task: .uploadData(Data()),
```

to:

```swift
task: .uploadData(
    Data(),
    options: UploadOptions(timeoutProfile: .uploadOptimized)
),
```

- [ ] **Step 4: Run the iOS GCS wiring test green**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests/testGCSCheckRangeEndpointUsesUploadOptimizedTimeoutProfile
```

Expected: PASS.

- [ ] **Step 5: Write the failing iOS Gemini wiring tests**

Add these tests near the existing Gemini direct upload tests:

```swift
func testGeminiDirectDataUploadUsesLargeFileTimeoutProfile() throws {
    let endpoint = try GeminiUploadEndpoints.directFileUpload(
        uploadURL: URL(string: "https://generativelanguage.googleapis.com/upload/v1beta/files")!,
        fileData: Data("video".utf8)
    )

    guard case .uploadData(_, let options) = endpoint.task else {
        XCTFail("Direct Gemini data upload must use uploadData")
        return
    }

    XCTAssertEqual(options.timeoutProfile, .largeFileUploadOptimized)
}

func testGeminiDirectFileUploadUsesLargeFileTimeoutProfile() throws {
    let fileURL = try makeTemporaryUploadFile(contents: Data("video".utf8))
    let endpoint = try GeminiUploadEndpoints.directFileUpload(
        uploadURL: URL(string: "https://generativelanguage.googleapis.com/upload/v1beta/files")!,
        fileURL: fileURL
    )

    guard case .uploadFile(_, let options) = endpoint.task else {
        XCTFail("Direct Gemini file upload must use uploadFile")
        return
    }

    XCTAssertEqual(options.timeoutProfile, .largeFileUploadOptimized)
}
```

If `makeTemporaryUploadFile(contents:)` does not exist, add this private helper to `NetworkWiringTests.swift`:

```swift
private func makeTemporaryUploadFile(contents: Data) throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let fileURL = directory.appendingPathComponent("upload.bin")
    try contents.write(to: fileURL)
    return fileURL
}
```

- [ ] **Step 6: Run the failing iOS Gemini wiring tests**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectDataUploadUsesLargeFileTimeoutProfile -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadUsesLargeFileTimeoutProfile
```

Expected: FAIL because Gemini direct upload still uses standard upload options.

- [ ] **Step 7: Wire iOS Gemini data/file uploads to the 3600s profile**

In `GeminiUploadRequests.swift`, change the data upload call to:

```swift
task: .uploadData(
    fileData,
    options: UploadOptions(timeoutProfile: .largeFileUploadOptimized)
)
```

Change the file upload options to:

```swift
options: UploadOptions(
    expectedFileSize: Int64(fileSize),
    timeoutProfile: .largeFileUploadOptimized
)
```

- [ ] **Step 8: Run iOS endpoint wiring tests green**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests/testGCSCheckRangeEndpointUsesUploadOptimizedTimeoutProfile -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectDataUploadUsesLargeFileTimeoutProfile -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadUsesLargeFileTimeoutProfile
```

Expected: PASS.

- [ ] **Step 9: Commit Task 2**

Run:

```bash
git add Mavio/Requests/GCSRequests.swift Mavio/Requests/GeminiUploadRequests.swift MavioTests/NetworkWiringTests.swift
git commit -m "feat: wire ios upload timeout profiles"
```

## Task 3: iOS Runtime Profile Routing

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`

- [ ] **Step 1: Write the failing iOS runtime routing test**

Add this test near the upload pipeline tests:

```swift
func testUploadTimeoutProfileMapsToExpectedSessionConfiguration() {
    XCTAssertNil(UploadTimeoutProfile.standard.sessionConfiguration)
    XCTAssertEqual(
        UploadTimeoutProfile.uploadOptimized.sessionConfiguration?.timeoutIntervalForResource,
        SessionConfiguration.uploadOptimized.timeoutIntervalForResource
    )
    XCTAssertEqual(
        UploadTimeoutProfile.largeFileUploadOptimized.sessionConfiguration?.timeoutIntervalForResource,
        SessionConfiguration.largeFileUploadOptimized.timeoutIntervalForResource
    )
}
```

- [ ] **Step 2: Run the iOS runtime mapping test**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadTimeoutProfileMapsToExpectedSessionConfiguration
```

Expected: PASS after Task 1. This locks the mapping before routing changes.

- [ ] **Step 3: Add the iOS profile-specific upload helper**

In `EndpointPipeline.swift`, add this helper inside `EndpointPipeline`:

```swift
private func collectedUpload(
    for request: URLRequest,
    body: UploadBody,
    responseBodyLimit: ResponseBodyLimit,
    options: UploadOptions,
    progressRelay: NetworkProgressRelay
) async throws -> (CollectedHTTPBody, HTTPURLResponse) {
    guard let sessionConfiguration = options.timeoutProfile.sessionConfiguration else {
        if let collectedSession = networkSession as? any CollectedHTTPBodyNetworkSession {
            return try await collectedSession.collectedUpload(
                for: request,
                body: body,
                responseBodyLimit: responseBodyLimit,
                progress: progressCallback(progressRelay, using: options)
            )
        }

        let (data, response) = try await networkSession.upload(
            for: request,
            body: body,
            responseBodyLimit: responseBodyLimit,
            progress: progressCallback(progressRelay, using: options)
        )
        return (
            CollectedHTTPBody(retainedData: data, observedByteCount: data.count),
            response
        )
    }

    let managedSession = URLSessionNetworkSession.makeCustomSession(configuration: sessionConfiguration)
    let uploadSession = URLSessionNetworkSession(managedSession: managedSession)
    defer { managedSession.finishTasksAndInvalidate() }
    return try await uploadSession.collectedUpload(
        for: request,
        body: body,
        responseBodyLimit: responseBodyLimit,
        progress: progressCallback(progressRelay, using: options)
    )
}
```

- [ ] **Step 4: Route both iOS upload branches through the helper**

In the collected-session branch, replace the upload cases with:

```swift
case .uploadFile(let fileURL, let options):
    try validateUploadFile(
        fileURL,
        expectedFileSize: options.expectedFileSize
    )
    return try await collectedUpload(
        for: prepared.urlRequest,
        body: .file(fileURL),
        responseBodyLimit: prepared.responseBodyLimit,
        options: options,
        progressRelay: progressRelay
    )
case .uploadData(let bodyData, let options):
    return try await collectedUpload(
        for: prepared.urlRequest,
        body: .data(bodyData),
        responseBodyLimit: prepared.responseBodyLimit,
        options: options,
        progressRelay: progressRelay
    )
```

In the fallback branch, replace the upload cases with the same helper calls.

- [ ] **Step 5: Run focused iOS upload tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter Upload
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadTimeoutProfileMapsToExpectedSessionConfiguration
```

Expected: PASS. Existing upload progress final timing must remain unchanged.

- [ ] **Step 6: Commit Task 3**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
git add Sources/MavioNetwork/Core/EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "feat: route ios uploads by timeout profile"
```

## Task 4: Android Upload Timeout Profile Model

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkTask.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkSessionConfiguration.kt`

- [ ] **Step 1: Write the failing Android model test**

Add this test near the existing timeout configuration tests:

```kotlin
@Test
fun `upload timeout profiles map to finite session configurations`() {
    assertEquals(UploadTimeoutProfile.Standard, UploadOptions.Standard.timeoutProfile)
    assertEquals(NetworkSessionConfiguration.Default.callTimeout, UploadTimeoutProfile.Standard.sessionConfiguration().callTimeout)
    assertEquals(600.seconds, UploadTimeoutProfile.UploadOptimized.sessionConfiguration().callTimeout)
    assertEquals(3600.seconds, UploadTimeoutProfile.LargeFileUploadOptimized.sessionConfiguration().callTimeout)

    val options = UploadOptions(
        expectedFileSize = 42,
        timeoutProfile = UploadTimeoutProfile.LargeFileUploadOptimized
    )

    assertEquals(42, options.expectedFileSize)
    assertEquals(UploadTimeoutProfile.LargeFileUploadOptimized, options.timeoutProfile)
}
```

Add imports if missing:

```kotlin
import com.mavio.network.core.UploadTimeoutProfile
import kotlin.time.Duration.Companion.seconds
```

- [ ] **Step 2: Run the failing Android model test**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest.upload\\ timeout\\ profiles\\ map\\ to\\ finite\\ session\\ configurations
```

Expected: FAIL because `UploadTimeoutProfile` and `UploadOptions.timeoutProfile` do not exist.

- [ ] **Step 3: Implement Android model and configuration mapping**

In `NetworkTask.kt`, replace `UploadOptions` with:

```kotlin
enum class UploadTimeoutProfile {
    Standard,
    UploadOptimized,
    LargeFileUploadOptimized;

    fun sessionConfiguration(): NetworkSessionConfiguration {
        return when (this) {
            Standard -> NetworkSessionConfiguration.Default
            UploadOptimized -> NetworkSessionConfiguration.UploadOptimized
            LargeFileUploadOptimized -> NetworkSessionConfiguration.LargeFileUploadOptimized
        }
    }
}

data class UploadOptions(
    val expectedFileSize: Long? = null,
    val timeoutProfile: UploadTimeoutProfile = UploadTimeoutProfile.Standard
) {
    companion object {
        val Standard = UploadOptions()
    }
}
```

In `NetworkSessionConfiguration.kt`, update the companion object:

```kotlin
companion object {
    val Default = NetworkSessionConfiguration()
    val UploadOptimized = NetworkSessionConfiguration(callTimeout = 600.seconds)
    val LargeFileUploadOptimized = NetworkSessionConfiguration(callTimeout = 3600.seconds)
}
```

- [ ] **Step 4: Run the Android model test green**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest.upload\\ timeout\\ profiles\\ map\\ to\\ finite\\ session\\ configurations
```

Expected: PASS.

- [ ] **Step 5: Commit Task 4**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git add src/main/kotlin/com/mavio/network/core/NetworkTask.kt src/main/kotlin/com/mavio/network/core/NetworkSessionConfiguration.kt src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt
git commit -m "feat: add android upload timeout profiles"
```

Then record the updated Android network submodule pointer in the Android root only after Task 5 or Task 6 also passes.

## Task 5: Android Production Endpoint Wiring

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GCSRequestsTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GCSRequests.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`

- [ ] **Step 1: Write the failing Android GCS wiring test**

In `GCSRequestsTest.kt`, add:

```kotlin
@Test
fun `check upload range uses upload optimized timeout profile`() {
    val endpoint = GCSEndpoints.checkUploadRange(
        URI("https://storage.googleapis.com/upload/session"),
        size = 42
    )

    val task = assertIs<NetworkTask.UploadData>(endpoint.task)

    assertEquals(UploadTimeoutProfile.UploadOptimized, task.options.timeoutProfile)
}
```

Add import:

```kotlin
import com.mavio.network.core.UploadTimeoutProfile
```

- [ ] **Step 2: Run the failing Android GCS wiring test**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.requests.GCSRequestsTest.check\\ upload\\ range\\ uses\\ upload\\ optimized\\ timeout\\ profile
```

Expected: FAIL because GCS still uses `UploadOptions.Standard`.

- [ ] **Step 3: Wire Android GCS to the 600s profile**

In `GCSRequests.kt`, change:

```kotlin
task = NetworkTask.UploadData(byteArrayOf()),
```

to:

```kotlin
task = NetworkTask.UploadData(
    byteArrayOf(),
    UploadOptions(timeoutProfile = UploadTimeoutProfile.UploadOptimized)
),
```

Add import:

```kotlin
import com.mavio.network.core.UploadTimeoutProfile
```

- [ ] **Step 4: Run the Android GCS wiring test green**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.requests.GCSRequestsTest.check\\ upload\\ range\\ uses\\ upload\\ optimized\\ timeout\\ profile
```

Expected: PASS.

- [ ] **Step 5: Write failing Android Gemini wiring tests**

In `GeminiUploadRequestsTest.kt`, add:

```kotlin
@Test
fun `direct data upload uses large file timeout profile`() {
    val endpoint = GeminiUploadEndpoints.directFileUpload(
        URI("https://generativelanguage.googleapis.com/upload/v1beta/files"),
        "video".encodeToByteArray()
    )

    val task = assertIs<NetworkTask.UploadData>(endpoint.task)

    assertEquals(UploadTimeoutProfile.LargeFileUploadOptimized, task.options.timeoutProfile)
}

@Test
fun `direct file upload uses large file timeout profile`() {
    val file = createTempFile().toPath()
    Files.write(file, "video".encodeToByteArray())

    val endpoint = GeminiUploadEndpoints.directFileUpload(
        URI("https://generativelanguage.googleapis.com/upload/v1beta/files"),
        file.toString()
    )

    val task = assertIs<NetworkTask.UploadFile>(endpoint.task)

    assertEquals(UploadTimeoutProfile.LargeFileUploadOptimized, task.options.timeoutProfile)
}
```

Add imports if missing:

```kotlin
import com.mavio.network.core.UploadTimeoutProfile
import java.nio.file.Files
```

- [ ] **Step 6: Run the failing Android Gemini wiring tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.requests.GeminiUploadRequestsTest.direct\\ data\\ upload\\ uses\\ large\\ file\\ timeout\\ profile --tests com.mavio.app.requests.GeminiUploadRequestsTest.direct\\ file\\ upload\\ uses\\ large\\ file\\ timeout\\ profile
```

Expected: FAIL because Gemini direct uploads still use `UploadOptions.Standard`.

- [ ] **Step 7: Wire Android Gemini data/file uploads to the 3600s profile**

In `GeminiUploadRequests.kt`, change the data upload task to:

```kotlin
task = NetworkTask.UploadData(
    fileData,
    UploadOptions(timeoutProfile = UploadTimeoutProfile.LargeFileUploadOptimized)
)
```

Change the file upload task to:

```kotlin
task = NetworkTask.UploadFile(
    filePath,
    UploadOptions(
        expectedFileSize = size,
        timeoutProfile = UploadTimeoutProfile.LargeFileUploadOptimized
    )
)
```

Add import:

```kotlin
import com.mavio.network.core.UploadTimeoutProfile
```

- [ ] **Step 8: Run Android endpoint wiring tests green**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.requests.GCSRequestsTest.check\\ upload\\ range\\ uses\\ upload\\ optimized\\ timeout\\ profile --tests com.mavio.app.requests.GeminiUploadRequestsTest.direct\\ data\\ upload\\ uses\\ large\\ file\\ timeout\\ profile --tests com.mavio.app.requests.GeminiUploadRequestsTest.direct\\ file\\ upload\\ uses\\ large\\ file\\ timeout\\ profile
```

Expected: PASS.

- [ ] **Step 9: Commit Task 5**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GCSRequests.kt mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GCSRequestsTest.kt mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt
git commit -m "feat: wire android upload timeout profiles"
```

## Task 6: Android Runtime Call Timeout Application

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`

- [ ] **Step 1: Write the failing Android runtime timeout test**

Add this test near the existing call timeout tests:

```kotlin
@Test
fun `upload timeout profile overrides call timeout for upload calls`() = runTest {
    val server = MockWebServer()
    server.enqueue(MockResponse().setBody("""{"ok":true}"""))
    server.start()
    try {
        val observedTimeoutMillis = CompletableDeferred<Long>()
        val transport = OkHttpNetworkTransport(
            configuration = NetworkSessionConfiguration(callTimeout = 100.milliseconds),
            testingHooks = OkHttpNetworkTransport.TestingHooks(
                afterNewCall = { call ->
                    observedTimeoutMillis.complete(call.timeout().timeoutNanos() / 1_000_000)
                }
            )
        )
        val response = transport.execute(
            preparedRequest(
                uri = URI(server.url("/upload").toString()),
                method = HttpMethod.Post,
                task = NetworkTask.UploadData(
                    "payload".encodeToByteArray(),
                    UploadOptions(timeoutProfile = UploadTimeoutProfile.UploadOptimized)
                )
            )
        )

        assertEquals(200, response.statusCode)
        assertEquals(600_000, observedTimeoutMillis.await())
    } finally {
        server.shutdown()
    }
}
```

If `TestingHooks.afterNewCall` does not exist, add it in the implementation step below. Add imports:

```kotlin
import kotlin.time.Duration.Companion.milliseconds
```

- [ ] **Step 2: Run the failing Android runtime timeout test**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest.upload\\ timeout\\ profile\\ overrides\\ call\\ timeout\\ for\\ upload\\ calls
```

Expected: FAIL because profile-specific call timeout is not applied and `TestingHooks.afterNewCall` may not exist.

- [ ] **Step 3: Add the Android testing hook**

In `OkHttpNetworkTransport.TestingHooks`, add:

```kotlin
val afterNewCall: (Call) -> Unit = {}
```

Make sure existing default constructor arguments remain source-compatible by giving it a default value.

- [ ] **Step 4: Apply the upload profile timeout to OkHttp calls**

In `executeAttempt`, after:

```kotlin
val call = client.newCall(okHttpRequest)
```

add:

```kotlin
request.task.uploadTimeoutProfile()
    ?.sessionConfiguration()
    ?.callTimeout
    ?.let { timeout ->
        call.timeout().timeout(timeout.toTimeoutMillis("upload callTimeout"), TimeUnit.MILLISECONDS)
    }
testingHooks.afterNewCall(call)
```

Add this helper near the bottom of `OkHttpNetworkTransport.kt`:

```kotlin
private fun NetworkTask.uploadTimeoutProfile(): UploadTimeoutProfile? {
    return when (this) {
        is NetworkTask.UploadData -> options.timeoutProfile.takeIf { it != UploadTimeoutProfile.Standard }
        is NetworkTask.UploadFile -> options.timeoutProfile.takeIf { it != UploadTimeoutProfile.Standard }
        NetworkTask.Plain,
        is NetworkTask.Body -> null
    }
}
```

Add import:

```kotlin
import com.mavio.network.core.UploadTimeoutProfile
```

- [ ] **Step 5: Run the Android runtime timeout test green**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest.upload\\ timeout\\ profile\\ overrides\\ call\\ timeout\\ for\\ upload\\ calls
```

Expected: PASS.

- [ ] **Step 6: Run Android upload regression tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest --tests com.mavio.network.NetworkPipelineTest
```

Expected: PASS. Existing upload progress final timing tests must remain green.

- [ ] **Step 7: Commit Task 6**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git add src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt
git commit -m "feat: apply android upload timeout profiles"
```

Then update the Android root repository's `mavio-network` submodule pointer:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-network
git commit -m "chore: update mavio-network upload timeout profiles"
```

## Task 7: Final Verification And Documentation Notes

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-28-android-network-call-timeout-operability.md`
- Optionally modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/2026-06-28-three-round-network-review.md`

- [ ] **Step 1: Run iOS package upload and model tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter Upload
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadOptionsCarriesTimeoutProfileWithoutBreakingExistingInitializers
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadTimeoutProfileMapsToExpectedSessionConfiguration
```

Expected: PASS.

- [ ] **Step 2: Run iOS app endpoint wiring tests**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests/testGCSCheckRangeEndpointUsesUploadOptimizedTimeoutProfile -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectDataUploadUsesLargeFileTimeoutProfile -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadUsesLargeFileTimeoutProfile
```

Expected: PASS.

- [ ] **Step 3: Run Android network and app tests**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest --tests com.mavio.network.NetworkPipelineTest :mavio-app-networking:test --tests com.mavio.app.requests.GCSRequestsTest --tests com.mavio.app.requests.GeminiUploadRequestsTest
```

Expected: PASS.

- [ ] **Step 4: Run diff hygiene checks**

Run:

```bash
git diff --check
cd /Users/leoqin/Developer/Mavio/mavio_android
git diff --check
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git diff --check
```

Expected: all commands produce no output and exit 0.

- [ ] **Step 5: Update the issue completion note**

Append this section to `2026-06-28-android-network-call-timeout-operability.md`:

```markdown
## Follow-up completion notes: upload profiles

- Default Android calls remain bounded by the 60s whole-call timeout.
- Production upload endpoints now opt into finite upload profiles instead of relying on the 60s default:
  - GCS upload range/probe uses the 600s upload-optimized profile.
  - Gemini direct data/file upload uses the 3600s large-file upload profile.
- iOS uses the same profile names through `UploadOptions` and maps them to existing `SessionConfiguration` presets.
- Android uses the same profile names through `UploadOptions` and applies the selected profile to OkHttp call timeout for upload calls.
- URL/host/path/baseURL input-defense findings remain intentionally deferred.
```

- [ ] **Step 6: Commit Task 7**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add Packages/MavioNetwork docs/superpowers/issues/2026-06-28-android-network-call-timeout-operability.md
git commit -m "docs: record upload timeout profile follow-up"
```

If `docs/network-review/2026-06-28-three-round-network-review.md` was intentionally edited during this task, stage it explicitly in a separate `git add` before the commit. Do not stage it just because it already exists as an untracked review artifact.

## Final Review

- [ ] Dispatch a spec-compliance reviewer with this plan and the approved design spec.
- [ ] Dispatch a code-quality reviewer focused on lifecycle, timeout semantics, and cross-platform parity.
- [ ] Fix any blocking findings with TDD.
- [ ] Run final verification commands from Task 7 again.
