# Network Test System Hardening Implementation Plan

> Historical test-system plan. CI and coverage gate state has advanced since this was written; use completed gate/coverage issues, `.github/workflows/`, and `Scripts/*.sh` as current truth.

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` for independent tasks and `tdd` / `superpowers:test-driven-development` for every behavior change. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the current iOS + Android network tests into a synchronized, repeatable test system: local scripts are the source of truth, GitHub Actions calls those scripts, coverage is uploaded as artifacts without thresholds, and shared contract fixtures verify both platforms against the same SSRF, header policy, and redirect expectations.

**Approved design:** `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

**Operating decisions:**

- Adopt route C from the design: execute route A first, then route B.
- CI surface is GitHub Actions plus local scripts. Scripts are canonical; workflows are thin wrappers.
- Coverage artifacts are collected first. No pass/fail thresholds in this phase.
- Real backend testing is manual-only via `workflow_dispatch`; it must not run on every PR.
- Golden fixtures start with SSRF, header policy, and redirect behavior. Decoder/error mapping is deferred.
- Platform risk gaps become follow-up issues instead of being silently folded into the CI setup.
- Do not touch unrelated untracked docs: `docs/MavioNetworkRequestArchitecture.mmd`, `docs/MavioNetworkRequestArchitecture.svg`, `docs/network-architecture/`.

**Tech Stack:** Bash, GitHub Actions, Swift/XCTest/SPM, Xcode `xccov`, Kotlin/JVM, Gradle Kotlin DSL, JUnit 5, Android Gradle Plugin, Kover or Gradle test reports, MockWebServer.

---

## File Structure

### iOS repository

- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
  - Local PR/unit gate for iOS package tests, iOS app network wiring tests, Android JVM network tests.
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
  - Local coverage artifact collector for iOS package/app tests and Android JVM tests.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
  - Reuse existing phase/log helpers where useful; keep real-backend runner behavior unchanged unless a small helper extraction is needed.
- Keep: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
  - Existing simulator discovery and real-backend XCTest runner remains the iOS device gate.
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
  - PR/push unit and coverage workflow.
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`
  - Manual real-backend workflow.
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/ssrf-hosts.json`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/header-policy.json`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/redirect-policy.json`
- Create or modify iOS test helpers under `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/`
  - Fixture loader and fixture-backed XCTest drivers.
- Modify app/network XCTest targets under `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/` only if the app wiring test command needs a stable subset.

### Android repository

- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`
  - Add coverage plugin/configuration only if needed for a reliable report task.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
  - Pass fixture path into tests and add coverage/test report wiring if needed.
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`
  - Pass fixture path into tests and add coverage/test report wiring if needed.
- Create or modify Android fixture helpers under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/`
  - Fixture loader and fixture-backed JUnit drivers.
- Create or modify Android app-networking tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/`
  - Header policy fixture driver if header behavior lives in app glue.

---

## Task 1: Local PR/Unit Gate Script

**Files:**

- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`

**Purpose:** Provide one local command that CI and developers can run before PR review. It must avoid real backend and device tests by default.

- [ ] **Step 1: Write the failing expectation first**

Run this command and confirm it currently fails because the script does not exist:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
Scripts/run-network-unit-tests.sh
```

Expected red result:

```text
zsh: no such file or directory: Scripts/run-network-unit-tests.sh
```

- [ ] **Step 2: Add script preflight and phase runner**

Create `Scripts/run-network-unit-tests.sh` with:

- `set -euo pipefail`
- repo discovery from the script directory
- `MAVIO_ANDROID_REPO` defaulting to `/Users/leoqin/Developer/Mavio/mavio_android`
- `MAVIO_TEST_LOG_DIR` defaulting to `.network-test-logs/unit/<timestamp>`
- timeout wrapper copied or lightly extracted from existing runner style
- `MAVIO_SKIP_IOS=1` and `MAVIO_SKIP_ANDROID=1` skips
- phase summary with PASS/FAIL/SKIP and log paths

- [ ] **Step 3: Add canonical phases**

The script should run these phases:

```bash
swift test --package-path Packages/MavioNetwork
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination "${MAVIO_IOS_TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 16}" \
  -only-testing:MavioTests/NetworkWiringTests \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO
cd "$MAVIO_ANDROID_REPO"
./gradlew :mavio-network:test :mavio-app-networking:test
```

If `NetworkWiringTests` is not the exact app test class name, discover the stable app networking test subset and use that exact target instead. Do not run `RealBackendLifecycleTests` in this script.

- [ ] **Step 4: Verify the script itself**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-unit-tests.sh
MAVIO_SKIP_ANDROID=1 Scripts/run-network-unit-tests.sh
MAVIO_SKIP_IOS=1 Scripts/run-network-unit-tests.sh
```

Commit after this task:

```bash
git add Scripts/run-network-unit-tests.sh
git commit -m "test: add local network unit gate"
```

---

## Task 2: Coverage Artifact Script

**Files:**

- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-coverage.sh`
- Modify only if needed: `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts`
- Modify only if needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts`
- Modify only if needed: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts`

**Purpose:** Produce inspectable coverage artifacts without thresholds.

- [ ] **Step 1: Red check**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
Scripts/run-network-coverage.sh
```

Expected red result: script missing.

- [ ] **Step 2: Add iOS coverage phases**

The script should create `.network-test-logs/coverage/<timestamp>/` and collect:

```bash
swift test --package-path Packages/MavioNetwork --enable-code-coverage
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination "${MAVIO_IOS_TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 16}" \
  -enableCodeCoverage YES \
  -resultBundlePath "$LOG_DIR/Mavio-Network.xcresult" \
  -only-testing:MavioTests/NetworkWiringTests \
  -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO
xcrun xccov view --report "$LOG_DIR/Mavio-Network.xcresult" > "$LOG_DIR/ios-xccov-report.txt"
```

If the package `.profdata` path differs by Swift version, log the discovered `.build` coverage files instead of failing report extraction.

- [ ] **Step 3: Add Android coverage/report phase**

Prefer Kover if it installs cleanly in this Gradle setup:

```kotlin
plugins {
    id("org.jetbrains.kotlinx.kover") version "<pinned-compatible-version>" apply false
}
```

Then enable report tasks for `:mavio-network` and `:mavio-app-networking`. If Kover causes configuration friction, fall back to standard Gradle XML/HTML test reports in this phase and open a follow-up issue for line coverage. The phase must still upload Android test reports.

- [ ] **Step 4: Verify coverage artifacts**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-coverage.sh
MAVIO_SKIP_ANDROID=1 Scripts/run-network-coverage.sh
MAVIO_SKIP_IOS=1 Scripts/run-network-coverage.sh
```

Expected output must print artifact paths.

Commit after this task:

```bash
git add Scripts/run-network-coverage.sh /Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/build.gradle.kts /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/build.gradle.kts
git commit -m "test: collect network coverage artifacts"
```

---

## Task 3: GitHub Actions Thin Wrappers

**Files:**

- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`

**Purpose:** Make CI invoke the same local scripts rather than duplicating behavior in YAML.

- [ ] **Step 1: Add PR/unit workflow**

Workflow triggers:

```yaml
on:
  pull_request:
    paths:
      - "Packages/MavioNetwork/**"
      - "MavioTests/**"
      - "Scripts/run-network-unit-tests.sh"
      - "Scripts/run-network-coverage.sh"
      - ".github/workflows/network-unit.yml"
  push:
    branches: [ main ]
```

Jobs:

- iOS unit job on `macos-latest`, runs `Scripts/run-network-unit-tests.sh` with `MAVIO_SKIP_ANDROID=1`.
- Android unit job on `ubuntu-latest`, checks out or receives Android repo path before running the Android phase. If cross-repo checkout credentials are not available, keep the job disabled behind a clearly named `workflow_dispatch` input and document the missing secret.
- Coverage job on `macos-latest`, runs `Scripts/run-network-coverage.sh` with Android skipped if the Android repo is unavailable in CI.
- Always upload `.network-test-logs/**` as artifact.

- [ ] **Step 2: Add manual real-backend workflow**

Workflow trigger:

```yaml
on:
  workflow_dispatch:
    inputs:
      base_url:
        required: false
        default: "http://testing.api.mavio.ai:9000"
      run_device_tests:
        required: false
        type: boolean
        default: false
```

It must run:

```bash
MAVIO_TEST_BASE_URL="${{ inputs.base_url }}" \
MAVIO_TEST_VERIFICATION_CODE="${{ secrets.MAVIO_TEST_VERIFICATION_CODE }}" \
MAVIO_SKIP_DEVICE_TESTS="$([[ '${{ inputs.run_device_tests }}' == 'true' ]] && echo 0 || echo 1)" \
Scripts/run-cross-platform-network-tests.sh
```

If GitHub expression + shell quoting becomes brittle, simplify by setting env keys at the job level.

- [ ] **Step 3: Verify workflow syntax locally**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby -e 'require "yaml"; Dir[".github/workflows/*.yml"].each { |f| YAML.load_file(f); puts f }'
```

Commit after this task:

```bash
git add .github/workflows/network-unit.yml .github/workflows/network-real-backend.yml
git commit -m "ci: add network test workflows"
```

---

## Task 4: Shared Contract Fixture Loader

**Files:**

- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/ssrf-hosts.json`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/header-policy.json`
- Create: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/redirect-policy.json`
- Create iOS fixture loader under `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/`
- Create Android fixture loader under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/`

**Purpose:** Both platforms read the same JSON files. The iOS repo owns fixtures; Android receives the path through env/system property.

- [ ] **Step 1: Add minimal fixture schema**

Use deliberately small JSON documents:

```json
{
  "version": 1,
  "cases": []
}
```

Each concrete task will fill one file with its domain cases.

- [ ] **Step 2: Add fixture path convention**

Fixture path resolution order:

1. `MAVIO_NETWORK_CONTRACT_FIXTURES`
2. JVM system property `mavio.networkContractFixtures` for Android
3. iOS fallback: repository root `NetworkContractFixtures`
4. Android fallback: sibling checkout `../mavio_ios/NetworkContractFixtures`

- [ ] **Step 3: Add loader smoke tests**

Add one iOS XCTest and one Android JUnit test proving the loader can read `version` and `cases` from all three fixture files.

Verification:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoader
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*ContractFixtureLoader*'
```

Commit after this task:

```bash
git add NetworkContractFixtures Packages/MavioNetwork/Tests /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin
git commit -m "test: add shared network contract fixtures"
```

---

## Task 5: SSRF Fixture Driver

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/ssrf-hosts.json`
- Modify iOS SSRF/external destination tests under `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/`
- Modify Android SSRF tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/`

**Purpose:** Close the current cross-platform gap where Android already covers `192.88.99.x` and iOS does not visibly mirror that anycast case.

- [ ] **Step 1: Red test**

Add `192.88.99.1`, IPv4-mapped IPv6, loopback, link-local, private IPv4, and documentation-safe public control hosts to `ssrf-hosts.json`. Update fixture driver tests to assert every `blocked: true` case is rejected.

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter ExternalDestination
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*ExternalDestination*'
```

At least the missing iOS 6to4/anycast case should fail before implementation if the production guard is absent.

- [ ] **Step 2: Green implementation**

Update only the platform guard code needed to make fixture cases pass. Do not broaden allow/deny rules without a fixture case.

- [ ] **Step 3: Refactor**

Keep fixture parsing small and typed. Avoid duplicating ad hoc host lists inside individual test files after the fixture driver exists.

Commit after this task:

```bash
git add NetworkContractFixtures Packages/MavioNetwork /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git commit -m "test: drive ssrf coverage from shared fixtures"
```

---

## Task 6: Header Policy Fixture Driver

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/header-policy.json`
- Modify iOS header policy tests under `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/`
- Modify Android header policy tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/` or `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/`

**Purpose:** Ensure both platforms use the new backend header contract and old headers stay removed.

- [ ] **Step 1: Fixture cases**

Include cases for:

- default protected endpoint
- public endpoint
- upload endpoint
- external destination endpoint
- old header names that must be absent
- new document-required headers that must be present

- [ ] **Step 2: Red tests**

Both platforms must fail if any old header appears or any required new header is omitted.

Commands:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Header
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test :mavio-app-networking:test --tests '*Header*'
```

- [ ] **Step 3: Green implementation**

Adjust only central header policy code. Do not add per-endpoint header hacks unless the backend spec truly distinguishes that endpoint.

Commit after this task:

```bash
git add NetworkContractFixtures Packages/MavioNetwork /Users/leoqin/Developer/Mavio/mavio_android/mavio-network /Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking
git commit -m "test: drive header policy from shared fixtures"
```

---

## Task 7: Redirect Policy Fixture Driver

**Files:**

- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/redirect-policy.json`
- Modify iOS redirect tests under `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/`
- Modify Android redirect tests under `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/`

**Purpose:** Make replay-safe redirect behavior explicit and equal across platforms.

- [ ] **Step 1: Fixture cases**

Include:

- same-origin GET may follow
- same-origin POST must not auto-follow
- body/upload request must not auto-follow
- cross-origin redirect must be rejected
- external destination redirect must be rejected

- [ ] **Step 2: Red tests**

Use MockWebServer or existing transport fakes so tests are deterministic and do not hit real backend.

Commands:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Redirect
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests '*Redirect*'
```

- [ ] **Step 3: Green implementation**

Only adjust redirect decision code needed by fixture cases.

Commit after this task:

```bash
git add NetworkContractFixtures Packages/MavioNetwork /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
git commit -m "test: drive redirect policy from shared fixtures"
```

---

## Task 8: Remove Real-Time Sleeps From Unit Tests

**Files:**

- Modify only affected tests:
  - `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/.../NetworkPipelineTests.swift`
  - `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/.../EndpointAuthPolicyTests.swift`
  - `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/.../TokenRefreshCoordinatorTest.kt`
  - `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/.../OkHttpTransportTest.kt`

**Purpose:** Reduce flake risk before CI starts treating these tests as a signal.

- [ ] **Step 1: Confirm offenders**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
rg -n "sleep|usleep|asyncAfter|Dispatchers\\.Default|delay\\(" Packages/MavioNetwork/Tests /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin
```

- [ ] **Step 2: Replace time waits with deterministic synchronization**

Use expectations, continuations, test clocks, latches, or controlled dispatchers. Avoid increasing timeouts as the fix.

- [ ] **Step 3: Verify repeatability**

Run the affected filters at least three times:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
for i in 1 2 3; do swift test --package-path Packages/MavioNetwork --filter NetworkPipeline; done
cd /Users/leoqin/Developer/Mavio/mavio_android
for i in 1 2 3; do ./gradlew :mavio-network:test --tests '*TokenRefreshCoordinatorTest*' --tests '*OkHttpTransportTest*'; done
```

Commit after this task:

```bash
git add Packages/MavioNetwork/Tests /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin
git commit -m "test: remove realtime waits from network tests"
```

---

## Task 9: Risk Gap Issues and Final Verification

**Files:**

- Create local issues under `/Users/leoqin/Developer/Mavio/mavio_ios/docs/superpowers/issues/`
- Optionally create: `/Users/leoqin/Developer/Mavio/mavio_ios/docs/network-test-system.md`

**Purpose:** Capture known test-system and production-risk gaps as explicit follow-up work.

- [ ] **Step 1: Publish follow-up issues**

Create one issue each for:

- iOS upload URL port validation parity
- iOS nil-expiry session/token parity
- retry idempotency shared fixtures
- decoder/error mapping shared fixtures
- close/stress determinism
- coverage thresholds after baseline artifacts exist
- Android CI cross-repo checkout/secrets if not solved in Task 3

- [ ] **Step 2: Final local verification**

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
bash -n Scripts/run-network-unit-tests.sh
bash -n Scripts/run-network-coverage.sh
Scripts/run-network-unit-tests.sh
Scripts/run-network-coverage.sh
MAVIO_SKIP_DEVICE_TESTS=1 Scripts/run-cross-platform-network-tests.sh
```

- [ ] **Step 3: Final review**

Use `superpowers:requesting-code-review` after all tests pass. Review focus:

- scripts are canonical and workflows are thin wrappers
- real-backend workflow is manual-only
- coverage has no thresholds
- fixtures are shared, not duplicated
- no old backend headers remain in header policy tests
- unrelated untracked docs are untouched

Final commit:

```bash
git status --short
git log --oneline -8
```

---

## Subagent Slices

Use subagents only for independent reads or implementation slices:

- Agent A: local scripts and workflow YAML.
- Agent B: iOS fixture loader and XCTest drivers.
- Agent C: Android fixture loader and JUnit drivers.
- Agent D: coverage wiring and artifact verification.
- Agent E: realtime wait cleanup.

Do not have subagents edit the same files concurrently. The main agent owns final integration, commits, and verification.
