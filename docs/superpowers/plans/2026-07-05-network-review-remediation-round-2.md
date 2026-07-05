# Network Review Remediation Round 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the remaining CI, parity, runtime, and documentation findings from the second multi-agent network review round.

**Architecture:** Keep changes narrow and behavior-driven. CI hardening lives in existing shell/Ruby validators, app auth seeding stays in app facade layers, core network replay changes stay in endpoint pipelines, and docs/issues record final policy decisions.

**Tech Stack:** Swift/XCTest/SwiftPM, Kotlin/JUnit/Gradle, Ruby YAML validation, Bash CI scripts, local markdown issues.

---

## Task 1: iOS CI/Test Gate Hardening

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Test: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/RealBackendLifecycleTests.swift`

- [ ] **Step 1: Confirm current gap**

Run:

```bash
rg -n "RealBackendConfigurationTests|NetworkWiringTests|RealBackendLifecycleTests|only-testing|continue-on-error|if: false" Scripts/run-network-unit-tests.sh Scripts/run-real-backend-tests.sh Scripts/validate-network-ci-config.rb
```

Expected: unit runner only includes `NetworkWiringTests`; real backend runner only includes `RealBackendLifecycleTests`.

- [ ] **Step 2: Add validator red tests**

Extend `validate-network-ci-config.rb` self-fixtures so disabling or making the Android JVM network test step / synchronized real backend test step non-blocking fails validation.

- [ ] **Step 3: Include `RealBackendConfigurationTests` in the unit gate**

Add an additional `-only-testing:MavioTests/RealBackendConfigurationTests` argument to the iOS network unit `xcodebuild test` invocation.

- [ ] **Step 4: Enforce enabled gate steps**

Add a helper equivalent to:

```ruby
def require_enabled_step(step, name)
  abort("error: #{name} must not be conditional") if step.key?("if")
  value = step.fetch("continue-on-error", false)
  abort("error: #{name} must not continue on error") if value == true || value.to_s.strip == "true"
end
```

Apply it to gate-bearing run steps validated by the script.

- [ ] **Step 5: Verify**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
bash -n Scripts/run-network-unit-tests.sh Scripts/run-real-backend-tests.sh
git diff --check
```

Expected: all commands pass.

## Task 2: Android Gradle Validator Fail-Closed

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

- [ ] **Step 1: Add failing self-tests**

Add negative fixtures that must fail validation:

```yaml
run: ./gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check || true
```

```yaml
if: ${{ false }}
run: ./gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check
```

- [ ] **Step 2: Harden parser**

Reject Gradle gate steps with any `if` field, any `continue-on-error`, or shell failure-masking/control operators in the executable command. At minimum reject `||`, `&& true`, `; true`, and pipe-to-true patterns.

- [ ] **Step 3: Verify**

Run:

```bash
bash Scripts/validate-gradle-dependency-verification-tests.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-network-ci-config.sh
git diff --check
```

Expected: self-tests include the new bypass cases and all pass.

## Task 3: iOS App Auth Seed Facade Parity

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Mavio/Networking/NetworkClient.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift`
- Optional docs: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

- [ ] **Step 1: Write failing iOS app facade test**

Add an XCTest that calls the new static app facade seed hook with a `JwtDetail` or equivalent app auth result and verifies the next protected request reads the seeded token from `UserCore`.

- [ ] **Step 2: Add minimal facade hook**

Add an iOS app-facing static method mirroring Android's current semantics:

```swift
public static func commitAuthSession(_ jwt: JwtDetail) async throws
```

The method should update `UserCore` and not add app state to `Packages/MavioNetwork`.

- [ ] **Step 3: Verify**

Run the focused XCTest:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO
```

Expected: new test passes.

## Task 4: Upload-File Replay Snapshot Parity and Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/EndpointPipeline.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Add iOS failing mutation test**

Add a replay-safe upload-file test where the source file is changed during snapshot capture. Expected behavior: request fails before network send with an invalid-request style error.

- [ ] **Step 2: Align iOS snapshot validation**

Record source file identity before copy and after copy. Reject if size, modification time, or stable file identity changed. Keep the immutable per-send snapshot for replay.

- [ ] **Step 3: Add cleanup coverage**

Add tests that stale `mavio-upload-replay-*` files are removed by an explicit cleanup path, then implement that cleanup path in each platform's snapshot helper.

- [ ] **Step 4: Verify**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'Upload|Replay|Snapshot|NetworkPipeline'
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests '*NetworkPipelineTest*'
```

Expected: focused tests pass.

## Task 5: Android Retry Budget and Close/Drain Race

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/AppAuthSessionCoordinatorTest.kt`

- [ ] **Step 1: Add retry budget failing test**

Add a test for `503, 503, 401, 503` proving 401 replay must not reset the logical retry budget.

- [ ] **Step 2: Carry logical retry budget across recursive calls**

Pass a shared attempt/budget state through transport retry, HTTP-status retry, and 401 replay.

- [ ] **Step 3: Add close/drain race failing test**

Add a test where refresh commit has started and `closeAndDrain()` begins. Expected behavior: drain waits for the started commit instead of forcing `StaleRefreshCommit`.

- [ ] **Step 4: Fix close/drain ordering**

Drain the coordinated session before marking the app coordinator closed for commits, or split closing state so already-started commits can finish.

- [ ] **Step 5: Verify**

Run:

```bash
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test :mavio-app-networking:test
```

Expected: focused and module tests pass.

## Task 6: P3 Docs, Fixtures, and Metadata Cleanup

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/*.md`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/*.json`
- Modify if needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/*FixtureTest.kt`

- [ ] **Step 1: Fix stale issue metadata**

Mark resolved auth ownership and retained response body issues complete or superseded. Remove stale `Label: ready-for-agent` from completed phase issues.

- [ ] **Step 2: Clarify contract doc**

Move Android-only `TransientTransportException` wording out of the parity/match section or explicitly call it Android-only.

- [ ] **Step 3: Decide fixture scope**

Either add shared upload-file retry fixture support or document that upload-file snapshot parity is covered by platform-local tests. Prefer shared fixture only if it can be implemented without large fixture loader expansion.

- [ ] **Step 4: Verify docs**

Run:

```bash
git diff --check
rg -n "Status: complete\\nLabel: ready-for-agent|blocked-needs-api-decision" docs/superpowers/issues
```

Expected: no stale ready-for-agent labels on completed issues and no obsolete blocked issues for already-resolved decisions.

## Final Verification

- [ ] Run iOS validation:

```bash
ruby Scripts/validate-network-ci-config.rb
swift test --package-path Packages/MavioNetwork
```

- [ ] Run Android validation:

```bash
bash Scripts/validate-network-ci-config.sh
bash Scripts/validate-gradle-dependency-verification.sh
bash Scripts/validate-gradle-dependency-verification-tests.sh
JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:check :mavio-app-networking:check
```

- [ ] Dispatch multi-agent final review for runtime, parity, CI, tests, and docs.
