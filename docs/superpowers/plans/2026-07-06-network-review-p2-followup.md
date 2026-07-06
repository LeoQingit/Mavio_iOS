# Network Review P2 Follow-Up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the latest multi-agent P2 findings while keeping deferred URL/host/path/baseURL input-defense work out of scope.

**Architecture:** Use small TDD slices. Runtime behavior changes stay local to endpoint/app facade code, pin changes are source-controlled and validator-backed, and docs changes reconcile current operator state without rewriting historical audit evidence.

**Tech Stack:** Kotlin/JUnit/Gradle, Swift/XCTest/Xcode, Ruby/Bash CI validators, local markdown issue tracker.

---

## Explicit Exclusions

- Do not change `UploadURLValidator` URL/host/path/baseURL validation behavior.
- Do not add new host/path/baseURL input-defense checks.
- Do not mark human-owned GitHub ruleset setup complete unless it has been verified outside the repo.

## Task 1: Android Gemini Forwarded Init Replay Policy

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt`

- [ ] **Step 1: Write failing endpoint-shape test**

Add an assertion to the existing forwarded init test or add a focused test:

```kotlin
@Test
fun `forwarded init is replay safe for refresh retry`() {
    val endpoint = GeminiUploadEndpoints.forwardedInit(
        path = MavioPath.static("/v1/gemini/files:init"),
        fileSize = 16,
        mimeType = "video/mp4",
        displayName = "clip"
    )

    assertEquals(EndpointReplayPolicy.ReplaySafe, endpoint.replayPolicy)
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest.forwarded init is replay safe for refresh retry'
```

Expected: fail because `forwardedInit` currently uses default `Automatic`.

- [ ] **Step 3: Implement minimal fix**

In `GeminiUploadRequests.kt`, pass:

```kotlin
replayPolicy = EndpointReplayPolicy.ReplaySafe
```

to the `Endpoint(...)` returned by `forwardedInit(...)`.

- [ ] **Step 4: Verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest'
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 5: Commit**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add mavio-app-networking/src/test/kotlin/com/mavio/app/requests/GeminiUploadRequestsTest.kt mavio-app-networking/src/main/kotlin/com/mavio/app/requests/GeminiUploadRequests.kt
git commit -m "fix: replay forwarded gemini init after refresh"
```

## Task 2: Cross-Repo Release Pair Pins

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/.github/network-ci/ios-ref.txt`
- Modify later if Android HEAD changes again: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/network-ci/android-ref.txt`

- [ ] **Step 1: Update Android iOS pin**

Set Android `.github/network-ci/ios-ref.txt` to:

```text
1b53a28132d204b7821491bd7e27ab638cf119a6
```

- [ ] **Step 2: Verify Android pin validator**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash Scripts/validate-network-ci-config.sh
```

Expected: exit 0.

- [ ] **Step 3: Commit Android pin**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
git add .github/network-ci/ios-ref.txt
git commit -m "chore: refresh ios network ref"
```

- [ ] **Step 4: Refresh iOS Android pin if Android HEAD changed**

If Task 1 or Task 2 created a new Android commit, update iOS `.github/network-ci/android-ref.txt` to that Android HEAD and run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
```

Expected: `network CI configuration ok`.

## Task 3: iOS UserCore Visibility Boundary

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Domain/UserCore.swift`
- Modify or add tests in: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Add source-shape test**

Add a test that reads `Mavio/Domain/UserCore.swift` and asserts `UserCore` is not declared public:

```swift
func testUserCoreIsNotPublicMutableAPI() throws {
    let source = try String(contentsOfFile: "Mavio/Domain/UserCore.swift", encoding: .utf8)
    XCTAssertFalse(source.contains("public actor UserCore"))
    XCTAssertTrue(source.contains("actor UserCore"))
}
```

- [ ] **Step 2: Verify RED**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testUserCoreIsNotPublicMutableAPI CODE_SIGNING_ALLOWED=NO
```

Expected: fail while `UserCore` is public.

- [ ] **Step 3: Narrow visibility**

Change:

```swift
public actor UserCore
```

to:

```swift
actor UserCore
```

Keep `User`, `Token`, and existing internal methods unchanged unless the compiler proves a narrower safe change.

- [ ] **Step 4: Verify GREEN**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
```

Expected: test suite passes.

- [ ] **Step 5: Commit**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add Mavio/Domain/UserCore.swift MavioTests/NetworkWiringTests.swift
git commit -m "fix: keep user session store internal"
```

## Task 4: Docs And Issue Governance Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-review/README.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-04-real-backend-base-url-secret-exfiltration.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-06-hitl-production-certificate-pinning-policy.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-06-27-network-test-github-actions.md`

- [ ] **Step 1: Supersede stale base-url workflow issue**

Mark `2026-07-04-real-backend-base-url-secret-exfiltration.md` complete or superseded, and state that `network-real-backend.yml` no longer has a `base_url` dispatch input. Link `2026-07-05-final-review-phase-2-real-backend-secrets.md` as the closing implementation record.

- [ ] **Step 2: Normalize HITL backlog index**

Update `docs/network-review/README.md` so the current HITL backlog includes or points to:

```text
docs/superpowers/issues/2026-06-27-android-ci-cross-repo-checkout-secrets.md
docs/superpowers/issues/2026-06-28-network-unit-required-release-gate.md
docs/superpowers/issues/2026-07-06-hitl-github-required-checks.md
docs/superpowers/issues/2026-07-06-hitl-standalone-android-network-ci.md
docs/superpowers/issues/2026-07-06-hitl-production-certificate-pinning-policy.md
docs/superpowers/issues/2026-07-06-hitl-unpinned-external-https-api-policy.md
docs/superpowers/issues/2026-07-06-hitl-upload-data-payload-limit-policy.md
```

- [ ] **Step 3: Pick canonical TLS pinning issue**

Keep `2026-07-06-hitl-production-certificate-pinning-policy.md` as canonical. Mark `2026-07-05-network-tls-pinning-hitl-decision.md` as superseded by the July 6 issue.

- [ ] **Step 4: Fix GitHub remote command note**

In `2026-06-27-network-test-github-actions.md`, replace the stale “no GitHub remote configured” wording with:

```text
This checkout has `origin` configured for `https://github.com/LeoQingit/Mavio_iOS.git`. The commands below can use the default remote; pass `--repo <owner>/<repo>` only when running from another checkout.
```

- [ ] **Step 5: Verify stale scans**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
rg -n "base_url|run_device_tests|no GitHub remote configured|2026-07-05-network-tls-pinning-hitl-decision.md`\\)" docs/network-review/README.md docs/superpowers/issues/2026-07-04-real-backend-base-url-secret-exfiltration.md docs/superpowers/issues/2026-06-27-network-test-github-actions.md docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md docs/superpowers/issues/2026-07-06-hitl-production-certificate-pinning-policy.md
```

Expected: no stale operator claims remain; historical explanation may mention removed `base_url` only as already fixed.

- [ ] **Step 6: Commit**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
git add docs/network-review/README.md docs/superpowers/issues/2026-07-04-real-backend-base-url-secret-exfiltration.md docs/superpowers/issues/2026-07-05-network-tls-pinning-hitl-decision.md docs/superpowers/issues/2026-07-06-hitl-production-certificate-pinning-policy.md docs/superpowers/issues/2026-06-27-network-test-github-actions.md
git commit -m "docs: reconcile network review HITL issues"
```

## Task 5: Final Verification And Review

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/2026-07-06-network-review-p2-followup-final-verification.md`

- [ ] **Step 1: Run final gates**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork
ruby Scripts/validate-network-ci-config.rb
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO

cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test :mavio-network:test --rerun-tasks
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash Scripts/validate-network-ci-config.sh
```

Expected: all pass.

- [ ] **Step 2: Dispatch read-only review agents**

Review runtime, parity/pins, API boundary, and docs governance. Expected: no unresolved P0/P1/P2 in implemented scope.

- [ ] **Step 3: Record final verification issue**

Create/update `docs/superpowers/issues/2026-07-06-network-review-p2-followup-final-verification.md` with completed status, commit SHAs, commands run, and review result.
