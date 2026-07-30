# Network Final Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the final multi-agent network review findings without changing URL/host/path/baseURL input-defense behavior or enabling ad hoc TLS pins.

**Architecture:** Each task is a vertical slice with tests first, minimal production changes, focused validation, commit, and two-stage review. Cross-repo pin/doc changes are kept separate from runtime changes so CI parity signals stay auditable.

**Tech Stack:** Swift/XCTest/SwiftPM, Kotlin/JUnit/Gradle, GitHub Actions YAML, Ruby/Bash validators, local markdown issue tracker.

---

## File Structure

- iOS root:
  - Modify: `.github/workflows/network-real-backend.yml`
  - Modify: `.github/network-ci/android-ref.txt` only if Android code-gate commit changes
  - Modify: `Scripts/run-real-backend-tests.sh`
  - Modify: `Scripts/run-cross-platform-network-tests.sh`
  - Modify: `Scripts/validate-network-ci-config.rb`
  - Modify: `Mavio/Networking/AppNetworkLogger.swift`
  - Modify: `MavioTests/NetworkWiringTests.swift`
  - Modify: `docs/superpowers/issues/*.md`
  - Create or update: TLS pinning blocking issue under `docs/superpowers/issues/`
- iOS package:
  - Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
  - Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Android root:
  - Modify: `.github/network-ci/ios-ref.txt`
  - Modify: `Scripts/validate-network-ci-config.sh`
  - Modify: `Scripts/validate-gradle-dependency-verification.sh`
  - Modify: `Scripts/validate-gradle-dependency-verification-tests.sh`
  - Modify: `docs/superpowers/issues/*.md`
  - Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
  - Modify: `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
  - Modify: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
  - Modify: `mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
  - Modify: `docs/android-network-contract.md`

---

### Task 1: Cross-Repo Pin and Tracker Metadata

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/superpowers/issues/2026-06-30-android-network-nonblocking-close-and-drain.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/superpowers/issues/2026-06-30-app-auth-drainable-close-adapter.md`
- Modify iOS issue files with noncanonical `Label:` drift only when `rg -n "^Label: (?!needs-triage|needs-info|ready-for-agent|ready-for-human|wontfix)" docs/superpowers/issues` finds drift.

- [ ] **Step 1: Write the failing pin check**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
test "$(cat .github/network-ci/ios-ref.txt)" = "$(git -C /Users/leoqin/Developer/Mavio/mavio_ios rev-parse HEAD)"
```

Expected before fix: FAIL, because the Android pin points to an older iOS commit.

- [ ] **Step 2: Update the iOS ref pin**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git -C /Users/leoqin/Developer/Mavio/mavio_ios rev-parse HEAD > .github/network-ci/ios-ref.txt
```

- [ ] **Step 3: Clarify Android issue caveats**

Replace Android-repo wording like:

```markdown
The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.
```

with:

```markdown
The current Android checkout ref for iOS CI is the iOS repo's `.github/network-ci/android-ref.txt`.
```

- [ ] **Step 4: Verify**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-network-ci-config.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-gradle-dependency-verification-tests.sh
git diff --check
```

Expected: all commands exit 0.

- [ ] **Step 5: Commit**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add .github/network-ci/ios-ref.txt docs/superpowers/issues
git commit -m "docs: update ios fixture pin and issue caveats"
```

---

### Task 2: Real-Backend Secret Handling

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] **Step 1: Write validator expectations**

In `Scripts/validate-network-ci-config.rb`, add assertions:

```ruby
real_backend = workflow(".github/workflows/network-real-backend.yml")
dispatch_inputs = real_backend.fetch("on").fetch("workflow_dispatch").fetch("inputs", {})
assert(!dispatch_inputs.key?("base_url"),
       "network-real-backend.yml must not expose base_url as workflow_dispatch input")

real_backend_body = script(".github/workflows/network-real-backend.yml")
assert(real_backend_body.include?("MAVIO_TEST_BASE_URL: ${{ secrets.MAVIO_TEST_BASE_URL || vars.MAVIO_TEST_BASE_URL }}"),
       "network-real-backend.yml must read base URL from secret/variable instead of workflow input")
```

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected before fix: FAIL.

- [ ] **Step 2: Remove `base_url` workflow input**

In `.github/workflows/network-real-backend.yml`, remove the `inputs.base_url` block and change:

```yaml
MAVIO_TEST_BASE_URL: ${{ inputs.base_url }}
```

to:

```yaml
MAVIO_TEST_BASE_URL: ${{ secrets.MAVIO_TEST_BASE_URL || vars.MAVIO_TEST_BASE_URL }}
```

- [ ] **Step 3: Close temp secret cleanup window**

In `Scripts/run-real-backend-tests.sh`, move cleanup registration immediately after `mktemp` and before writing the verification code. Preserve existing redaction behavior.

Required shape:

```bash
VERIFICATION_CODE_FILE="$(mktemp)"
timeout_temp_files=("$VERIFICATION_CODE_FILE")
chmod 600 "$VERIFICATION_CODE_FILE"
printf "%s" "$VERIFICATION_CODE" >"$VERIFICATION_CODE_FILE"
```

- [ ] **Step 4: Harden Android instrumentation secret file permissions**

In `Scripts/run-cross-platform-network-tests.sh`, after `local_secret_file="$(mktemp)"`, add:

```bash
chmod 600 "$local_secret_file"
```

When writing the device-side file, use:

```bash
adb_run_as_with_timeout sh -c 'umask 077; cat > files/mavio-real-backend-verification-code.txt; chmod 600 files/mavio-real-backend-verification-code.txt' <"$local_secret_file" >>"$LOG_DIR/android_verification_code_push.log" 2>&1
```

- [ ] **Step 5: Verify**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
bash -n Scripts/run-real-backend-tests.sh Scripts/run-cross-platform-network-tests.sh
git diff --check
```

Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add .github/workflows/network-real-backend.yml Scripts/run-real-backend-tests.sh Scripts/run-cross-platform-network-tests.sh Scripts/validate-network-ci-config.rb
git commit -m "ci: keep real backend base url out of workflow inputs"
```

---

### Task 3: iOS App Logger Sanitization

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/AppNetworkLogger.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Add failing source audit**

Add or update a test in `NetworkWiringTests.swift` that asserts `AppNetworkLogger` uses sanitized event text and does not read raw `diagnosticSummary` or `event.message` into OSLog interpolation.

Expected assertion shape:

```swift
let source = try appNetworkLoggerSource()
XCTAssertTrue(source.contains("let sanitized = String(describing: event)"))
XCTAssertFalse(source.contains("event.failure?.diagnosticSummary ?? \"\""))
XCTAssertFalse(source.contains("event.message ?? \"\""))
```

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerUsesSanitizedObservationText CODE_SIGNING_ALLOWED=NO
```

Expected before fix: FAIL.

- [ ] **Step 2: Sanitize before OSLog**

In `AppNetworkLogger.swift`, compute:

```swift
let sanitized = String(describing: event)
```

Log the sanitized text as private payload and keep only stable non-secret fields public if needed:

```swift
logger.error("network_event=\(sanitized, privacy: .private)")
```

Use the same shape for debug/notice/info.

- [ ] **Step 3: Verify**

Run the focused `NetworkWiringTests` test, then:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkObservationEvent
git diff --check
```

- [ ] **Step 4: Commit**

```bash
git add Mavio/Networking/AppNetworkLogger.swift MavioTests/NetworkWiringTests.swift
git commit -m "fix: sanitize app network log payloads"
```

---

### Task 4: iOS Replay-Safe Upload File Snapshot

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing behavior test**

Add a test mirroring Android:

```swift
func testReplaySafeUploadFileRetryUsesStableSnapshotWhenOriginalFileChanges() async throws {
    let fileURL = temporaryFileURL()
    try Data("first".utf8).write(to: fileURL)
    let session = MutatingUploadFileRetrySession(fileURL: fileURL) {
        try Data("again".utf8).write(to: fileURL)
    }
    let client = testClient(session: session)
    let endpoint = Endpoint<EmptyResponse>(
        destination: .mavio(path: .static("/v1/upload"), auth: .none),
        method: .post,
        task: .uploadFile(fileURL, options: .standard),
        replayPolicy: .replaySafe,
        transportRetryPolicy: .retryTransientFailures,
        responseDecoder: .empty
    )

    _ = try await client.send(endpoint)

    XCTAssertEqual(session.uploadBodies, [Data("first".utf8), Data("first".utf8)])
    XCTAssertTrue(session.uploadURLs.allSatisfy { $0 != fileURL })
    XCTAssertEqual(Set(session.uploadURLs).count, 1)
    XCTAssertFalse(FileManager.default.fileExists(atPath: session.uploadURLs[0].path))
}
```

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter testReplaySafeUploadFileRetryUsesStableSnapshotWhenOriginalFileChanges
```

Expected before fix: FAIL.

- [ ] **Step 2: Implement snapshot helper**

Add a small private helper in `EndpointPipeline.swift`:

```swift
private struct UploadFileReplaySnapshot {
    let url: URL
    let options: UploadOptions

    func endpointTask() -> NetworkTask {
        .uploadFile(url, options: options)
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: url)
    }
}
```

Add capture logic only when `EndpointReplayRules.allowsReplay(endpoint)` and task is `.uploadFile`.

- [ ] **Step 3: Use snapshot task for all attempts**

Thread a snapshot task through recursive retry/401 calls so the prepared request uses the snapshot URL for each attempt. Keep non-replayable upload-file behavior unchanged.

- [ ] **Step 4: Verify**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'testReplaySafeUploadFileRetryUsesStableSnapshotWhenOriginalFileChanges|testRefreshableUploadFileRetriesUnauthorizedWithNewToken'
swift test --package-path Packages/MavioNetwork
git diff --check
```

- [ ] **Step 5: Commit**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
git add Sources/MavioNetwork/Core/EndpointPipeline.swift Tests/MavioNetworkTests/NetworkPipelineTests.swift
git commit -m "fix: snapshot replayable upload files"
```

Then update the iOS root submodule pointer:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add Packages/MavioNetwork
git commit -m "chore: update ios network snapshot replay"
```

---

### Task 5: Android App Auth Token Seed and Borrowed Injected Auth

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`

- [ ] **Step 1: Add failing token seed test**

Add test:

```kotlin
@Test
fun `committing auth token seeds production auth session`() = runTest {
    val store = RecordingUserSessionStore()
    val coordinator = AppAuthSessionCoordinator(
        userCore = store,
        refreshTokenLoader = { JwtDetail("refresh", expiresAt = null) }
    )

    coordinator.commitAuthSession(JwtDetail("initial", expiresAt = null))

    assertEquals("initial", coordinator.currentAccessToken())
}
```

Expected before fix: compile FAIL.

- [ ] **Step 2: Add failing borrowed injected auth test**

Add test that creates two clients from the same `RecordingCloseableAuthSession`, closes one client, and asserts the shared auth delegate is not closed before the caller closes it.

- [ ] **Step 3: Implement narrow commit API**

In `AppAuthSessionCoordinator`, add:

```kotlin
suspend fun commitAuthSession(jwt: JwtDetail) {
    userCore.update(Token(token = jwt.token, expiresAt = jwt.expiresAtDate))
}
```

In `MavioAPIClient`, expose a narrow app-facing method:

```kotlin
suspend fun commitAuthSession(jwt: JwtDetail) {
    val authSession = activeSharedClientAuthSession()
    (authSession as? AppAuthSessionCoordinator)?.commitAuthSession(jwt)
        ?: throw NetworkError.InvalidRequest("Shared auth session cannot commit app auth session.")
}
```

Use the existing structure if a better internal reference to the coordinator exists; do not expose `UserCore`.

- [ ] **Step 4: Make injected auth borrowed by default**

Change `Dependencies.production/static/placeholderForTesting` so supplied `authSession` is passed through directly and only the session owner lease is closed by the client wrapper. Do not wrap supplied auth in `OwnedCustomAuthSession` unless an explicit owned-auth factory is added.

- [ ] **Step 5: Verify**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests '*AppAuthSessionCoordinatorTest*' --tests '*MavioAPIClientTest*'
git diff --check
```

- [ ] **Step 6: Commit**

```bash
git add mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt
git commit -m "fix: seed app auth session explicitly"
```

---

### Task 6: Android CI Validator YAML Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

- [ ] **Step 1: Add failing validator tests**

Extend `validate-gradle-dependency-verification-tests.sh` with fixtures where required Gradle task strings appear only in comments or disabled steps. Expected: validator fails.

Example bad workflow:

```yaml
jobs:
  android-network-unit:
    steps:
      - name: Disabled Android network JVM tests
        if: false
        run: >
          ./gradlew --no-daemon --dependency-verification strict
          :mavio-network:check
          :mavio-app-networking:check
```

- [ ] **Step 2: Implement semantic parser**

Use Ruby from the shell validator or replace the shell validator body with a Ruby YAML parse. Required semantic checks:

- Workflow file parses as YAML.
- At least one step has a `run` command containing `./gradlew`.
- That step is not `if: false`.
- That step does not have `continue-on-error: true`.
- The run command contains `--dependency-verification strict`, `:mavio-network:check`, and `:mavio-app-networking:check`.
- No accepted step uses `:mavio-app-networking:test` without `:mavio-app-networking:check`.

- [ ] **Step 3: Verify**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-network-ci-config.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-gradle-dependency-verification-tests.sh
git diff --check
```

- [ ] **Step 4: Commit**

```bash
git add Scripts/validate-network-ci-config.sh Scripts/validate-gradle-dependency-verification.sh Scripts/validate-gradle-dependency-verification-tests.sh
git commit -m "ci: parse android workflow gates semantically"
```

---

### Task 7: Contract Docs and TLS Pinning HITL Issue

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/*.md`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md`

- [ ] **Step 1: Update contract docs**

Document:

- Replay-safe file uploads use immutable snapshots for replay.
- Android `closeAndDrain()` is Android-only lifecycle API for coroutine cleanup.
- Refresh coordinator advanced API asymmetry is intentional unless Task 5 changed it.

- [ ] **Step 2: Create TLS HITL issue**

Create issue with:

```markdown
# Network TLS Pinning HITL Decision

Status: blocked-needs-human-api-decision
Label: security

## What to decide

Provide official SPKI pins, backup pins, rotation/rollback policy, and platform failure behavior before production TLS pinning is enabled.

## Acceptance criteria

- [ ] Current and backup SPKI pins are supplied by the backend/security owner.
- [ ] Rotation procedure is documented.
- [ ] iOS and Android debug/test transports can opt out safely.
- [ ] Production hosts enforce pins after the above are approved.

## Blocked by

Human security/API decision.
```

- [ ] **Step 3: Verify**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
rg -n "TLS Pinning HITL|blocked-needs-human-api-decision|SPKI" docs/superpowers/issues
git diff --check
```

- [ ] **Step 4: Commit**

Commit iOS docs and Android contract docs separately if both repos are touched.

---

### Task 8: Cross-Repo Pins and Final Verification

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/network-ci/android-ref.txt` if Android code commits changed.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt` if iOS code commits changed.

Historical note, reconciled 2026-07-05: this final verification checklist is superseded by `docs/superpowers/issues/2026-07-05-final-review-phase-8-final-verification.md`. Leave the unchecked boxes below as plan history, not ready-for-agent work.

- [ ] **Step 1: Update cross-repo pins**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git -C /Users/leoqin/Developer/Mavio/mavio_android rev-parse HEAD > .github/network-ci/android-ref.txt
git add .github/network-ci/android-ref.txt
git commit -m "chore: update android ci pin"

cd /Users/leoqin/Developer/Mavio/mavio_android
git -C /Users/leoqin/Developer/Mavio/mavio_ios rev-parse HEAD > .github/network-ci/ios-ref.txt
git add .github/network-ci/ios-ref.txt
git commit -m "chore: update ios fixture pin"
```

- [ ] **Step 2: Run full verification**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
swift test --package-path Packages/MavioNetwork
MAVIO_SKIP_IOS=1 JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home Scripts/run-network-unit-tests.sh

cd /Users/leoqin/Developer/Mavio/mavio_android
bash Scripts/validate-network-ci-config.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-gradle-dependency-verification-tests.sh
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check
```

- [ ] **Step 3: Run multi-agent final review**

Dispatch reviewers for:

- iOS runtime.
- Android runtime/app auth.
- CI/secret handling.
- Fixture parity.
- Docs/issues/ref pins.

All Critical and Important findings must be fixed or explicitly documented as accepted HITL risk before completion.

- [ ] **Step 4: Confirm clean worktrees**

Run:

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_ios status --short
git -C /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android status --short
git -C /Users/leoqin/Developer/Mavio/mavio_android/mavio-network status --short
```

Expected: no output.

---

## Self-Review Notes

- Spec coverage: all review findings map to a task. TLS pinning is intentionally represented as HITL issue, not production pin activation.
- Placeholder scan: no TBD/TODO placeholders are present.
- Type consistency: Swift/Kotlin examples name the intended public or private behavior; before each edit, inspect the referenced existing test helper and preserve its naming/style.
