# Network Review Governance And Upload Memory Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest multi-agent review findings around review governance, Android endpoint snapshot semantics, Android upload memory copies, and Gemini memory-backed upload guidance.

**Architecture:** Keep runtime changes narrow. Android model constructors snapshot mutable caller collections, Android transport gets an internal no-extra-copy accessor while public getters stay defensive, and Gemini upload overloads are documented/tested as memory-backed small-payload APIs without adding a hard payload cap.

**Tech Stack:** Markdown local issue tracker, Ruby CI validator, Kotlin/JUnit/Gradle, Swift/XCTest/Xcode.

---

## Explicit Exclusions

- Do not implement URL/host/path/baseURL runtime input-defense hardening.
- Do not add a global `NetworkTask.UploadData` size cap.
- Do not add a Gemini endpoint hard cap in this batch.
- Do not mark human-owned GitHub/ruleset setup complete unless external repository configuration has been verified.

## Task 1: Governance Docs And Validator

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-24-network-external-destination-ipv6-hardening.md`
- Modify targeted completed phase issue metadata under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

- [ ] **Step 1: Write failing validator check for stale pin variable wording**

Add a check to `Scripts/validate-network-ci-config.rb` that scans current review guidance files and fails if they contain `MAVIO_ANDROID_REF` or `MAVIO_IOS_REF` outside explicit historical/superseded context. Start with `docs/network-review/2026-06-28-missing-test-checklist.md` and `docs/network-review/2026-06-28-three-round-network-review.md` because those are the known stale files.

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected: fail while the stale wording remains.

- [ ] **Step 2: Reconcile current review index and HITL backlog**

Update `docs/network-review/README.md` so current state points at:

```text
docs/superpowers/issues/2026-07-06-round4-phase-6-final-verification.md
docs/superpowers/issues/2026-07-06-network-review-p2-followup-final-verification.md
```

Add still-open governance/HITL items to the current backlog:

```text
docs/superpowers/issues/2026-06-27-network-test-github-actions.md
docs/superpowers/issues/2026-07-03-network-review-hitl-governance-and-public-api.md
```

- [ ] **Step 3: Remove stale current pin variable guidance**

Change stale current guidance in:

```text
docs/network-review/2026-06-28-missing-test-checklist.md
docs/network-review/2026-06-28-three-round-network-review.md
```

The current guidance must say that cross-repo pins come from checked-in pin files, not mutable `MAVIO_ANDROID_REF` / `MAVIO_IOS_REF` variables.

- [ ] **Step 4: Normalize issue metadata and deferral blocker wording**

For completed phase issues currently missing top-level status, add:

```markdown
Status: complete
Label: complete
```

For the IPv6 URL input-defense deferral issue, replace `None - can start immediately` with a blocker pointing at:

```text
2026-06-28-network-deferred-url-input-defense-backlog.md
```

- [ ] **Step 5: Verify and commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected: `network CI configuration ok`.

Commit:

```bash
git add docs/network-review/README.md Scripts/validate-network-ci-config.rb docs/network-review/2026-06-28-missing-test-checklist.md docs/network-review/2026-06-28-three-round-network-review.md docs/superpowers/issues
git commit -m "docs: reconcile network review governance"
```

## Task 2: Android Endpoint Collection Snapshots

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/Endpoint.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/RequestBody.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/EndpointContractTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ByteArraySemanticsTest.kt`

- [ ] **Step 1: Write failing snapshot tests**

Add tests proving:

```kotlin
val headers = mutableMapOf("X-Test" to "before")
val query = mutableListOf(QueryItem("q", "before"))
val endpoint = Endpoint(
    destination = NetworkDestination.Mavio(MavioPath.static("/test"), MavioAuthPolicy.None),
    headers = headers,
    queryItems = query,
    responseDecoder = ResponseDecoder.empty()
)
headers["X-Test"] = "after"
query[0] = QueryItem("q", "after")
assertEquals("before", endpoint.headers["X-Test"])
assertEquals(QueryItem("q", "before"), endpoint.queryItems.single())
```

and:

```kotlin
val fields = mutableMapOf("name" to "before")
val body = RequestBody.Form(fields)
fields["name"] = "after"
assertEquals("before", body.fields["name"])
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.EndpointContractTest' --tests 'com.mavio.network.ByteArraySemanticsTest'
```

Expected: fail before implementation.

- [ ] **Step 2: Implement constructor snapshots**

Convert `Endpoint` from primary-constructor property storage to a class/data-class shape that snapshots `headers.toMap()` and `queryItems.toList()` in `init`, while preserving data-class equality/copy behavior if possible.

For `RequestBody.Form`, make it a class with:

```kotlin
class Form(fields: Map<String, String>) : RequestBody() {
    val fields: Map<String, String> = fields.toMap()
    override fun equals(other: Any?): Boolean = other is Form && fields == other.fields
    override fun hashCode(): Int = fields.hashCode()
    override fun toString(): String = "Form(fields=$fields)"
}
```

- [ ] **Step 3: Verify and commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.EndpointContractTest' --tests 'com.mavio.network.ByteArraySemanticsTest'
```

Expected: `BUILD SUCCESSFUL`.

Commit:

```bash
git add mavio-network/src/main/kotlin/com/mavio/network/core/Endpoint.kt mavio-network/src/main/kotlin/com/mavio/network/core/RequestBody.kt mavio-network/src/test/kotlin/com/mavio/network/EndpointContractTest.kt mavio-network/src/test/kotlin/com/mavio/network/ByteArraySemanticsTest.kt
git commit -m "fix: snapshot android endpoint inputs"
```

## Task 3: Android UploadData Transport Accessor

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkTask.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ByteArraySemanticsTest.kt`
- Modify or add targeted transport test in `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [ ] **Step 1: Write failing tests**

Add a test that the public getter is still defensive:

```kotlin
val task = NetworkTask.UploadData(byteArrayOf(1, 2, 3))
task.data[0] = 9
assertContentEquals(byteArrayOf(1, 2, 3), task.data)
```

Add a source-contract test or targeted transport test proving `OkHttpNetworkTransport` no longer uses `task.data` for upload-data request body construction and instead uses an internal accessor. This is acceptable as a source contract because the behavior is about allocation shape, not wire bytes.

- [ ] **Step 2: Implement internal accessor**

In `NetworkTask.UploadData`, add:

```kotlin
internal fun dataForTransport(): ByteArray = storedData
```

In `OkHttpNetworkTransport`, replace upload-data request body construction from `task.data` to `task.dataForTransport()`.

- [ ] **Step 3: Verify and commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.ByteArraySemanticsTest' --tests 'com.mavio.network.OkHttpTransportTest'
```

Expected: `BUILD SUCCESSFUL`.

Commit:

```bash
git add mavio-network/src/main/kotlin/com/mavio/network/core/NetworkTask.kt mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt mavio-network/src/test/kotlin/com/mavio/network/ByteArraySemanticsTest.kt mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt
git commit -m "fix: avoid extra upload data transport copy"
```

## Task 4: Gemini Memory-Backed Upload Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Requests/GeminiUploadRequests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-06-hitl-upload-data-payload-limit-policy.md`

- [ ] **Step 1: Write failing source-shape tests**

Add Android test assertions that the production source text for `GeminiUploadEndpoints.directFileUpload(uploadURL, fileData)` contains:

```text
memory-backed
small payload
file-backed
```

Add iOS `NetworkWiringTests` source-shape assertions for the same wording around the `fileData: Data` overload.

- [ ] **Step 2: Add KDoc / doc comments**

Document Android `ByteArray` overload as:

```text
Memory-backed upload for small payloads. For large Gemini uploads, prefer the file-backed overload so the transport can stream from disk without retaining multiple payload copies.
```

Document iOS `Data` overload with the same API-level semantics.

Update the HITL payload limit issue to record the current decision: no global cap and no endpoint hard cap in this batch; memory-backed overloads are documented as small-payload APIs, with file-backed overloads preferred for large uploads.

- [ ] **Step 3: Verify and commit**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest'

cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
```

Expected: both pass.

Commit Android and iOS changes separately:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt
git commit -m "docs: document gemini memory backed uploads"

cd /Users/leoqin/Developer/Mavio/mavio_ios
git add Mavio/Requests/GeminiUploadRequests.swift MavioTests/NetworkWiringTests.swift docs/superpowers/issues/2026-07-06-hitl-upload-data-payload-limit-policy.md
git commit -m "docs: document gemini memory backed uploads"
```

## Task 5: Cross-Repo Pins And Final Verification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/network-ci/android-ref.txt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`
- Create/modify final verification issue under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`

- [ ] **Step 1: Refresh pins after substantive commits**

Set iOS `.github/network-ci/android-ref.txt` to the latest substantive Android commit. Set Android `.github/network-ci/ios-ref.txt` to the latest substantive iOS commit. Do not recursively chase pin-only/docs-only commits.

- [ ] **Step 2: Run final gates**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO

cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash Scripts/validate-network-ci-config.sh
```

- [ ] **Step 3: Dispatch read-only review agents**

Review:

- Android model snapshot semantics.
- Android upload memory/accessor semantics.
- Gemini memory-backed upload documentation parity.
- Governance docs/validator/issue metadata.
- Cross-repo pin consistency.

Expected: no unresolved P0/P1/P2 in the implemented scope.

- [ ] **Step 4: Record final verification and commit**

Create/update a final issue with gate results, commit SHAs, pin targets, and review summaries.

Commit:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add docs/superpowers/issues .github/network-ci/android-ref.txt
git commit -m "docs: complete governance upload memory verification"
```
