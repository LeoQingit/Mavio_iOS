# Network Rereview Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the actionable findings from the 2026-07-04 multi-agent rereview without expanding public API surface unnecessarily.

**Architecture:** Keep fixes local to the existing network runtime boundaries. Privacy fixes sanitize output at source, iOS summary scanning enforces existing byte budgets, upload sessions preserve parent delegate behavior, Android auth ownership becomes borrowed-by-default, and delivery cleanup makes the current staged state reproducible.

**Tech Stack:** Swift Package tests, XCTest, Kotlin/JVM tests, Gradle, Bash, Ruby CI validators, local markdown issue tracker.

---

### Task 1: Redact iOS Real Backend Output

**Files:**
- Modify: `Scripts/run-cross-platform-network-tests.sh`
- Modify: `MavioTests/RealBackendLifecycleTests.swift`
- Modify: `Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Test: `Scripts/validate-network-ci-config.rb`
- Test: `Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`

- [ ] **Step 1: Write failing assertions**

Add validator assertions that `run-cross-platform-network-tests.sh` does not contain parent-process `printf` statements that print raw `$BASE_URL`.

Add smoke-tool unit coverage that an invalid `MAVIO_TEST_BASE_URL` error does not include the raw value.

- [ ] **Step 2: Run red checks**

Run:

```bash
ruby Scripts/validate-network-ci-config.rb
swift test --package-path Tools/MavioBackendSmoke --filter DisposableAccountTests
```

Expected: validator and/or smoke test fails because raw base URL output still exists.

- [ ] **Step 3: Implement minimal redaction**

Change parent summary and preflight output to `Base URL: present (redacted)`. Change invalid base URL diagnostics to report presence without echoing the raw value.

- [ ] **Step 4: Run green checks**

Run the same commands. Expected: PASS.

### Task 2: Sanitize iOS Test Failure Error Output

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/RuntimeContractFixtureTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`

- [ ] **Step 1: Add failing guard**

Add or extend a test/source audit that fails if package tests contain direct `\\(error)` interpolation in failure messages for `NetworkError` paths.

- [ ] **Step 2: Run red check**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkErrorBackendTests
```

Expected: FAIL until raw interpolation sites are removed or the guard is satisfied.

- [ ] **Step 3: Replace raw interpolation**

Use a sanitized helper that renders error type and `diagnosticSummary` where available, without enum associated payload dumps.

- [ ] **Step 4: Run green check**

Run the same test command. Expected: PASS.

### Task 3: Bound iOS Backend Summary Scanning

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Add direct-data oversized test**

Add a test where a body larger than `NetworkError.maxBackendSummaryScanBytes` places `code/msg` only after the scan budget. `NetworkError.fromHTTPFailure(statusCode:data:)` must not decode that late summary.

- [ ] **Step 2: Add delegate oversized chunk test**

Add a URLSession delegate path test that sends one chunk larger than the scan cap with `code/msg` beyond the scan budget. The collected backend summary must be nil.

- [ ] **Step 3: Run red tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkErrorBackendTests|NetworkPipelineTests'
```

Expected: FAIL because current code scans too much.

- [ ] **Step 4: Implement byte-budget bounds**

Limit direct summary decoding to `maxBackendSummaryScanBytes`. In the collector, append only the remaining scanner budget to `BackendErrorSummaryStreamScanner`.

- [ ] **Step 5: Run green tests**

Run the same command. Expected: PASS.

### Task 4: Preserve iOS Upload Session Delegate Behavior

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Add failing delegate inheritance test**

Create a parent `URLSessionNetworkSession` with an explicit recording delegate. Create a long-timeout upload session through `makeUploadSession` and assert the derived session routes delegate callbacks through the explicit delegate while keeping safe redirect behavior.

- [ ] **Step 2: Run red test**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: FAIL because the upload session currently uses `delegate: nil`.

- [ ] **Step 3: Implement delegate preservation**

Expose the effective delegate from `ManagedURLSession`/router internally, and let `makeUploadSession` pass that delegate into `makeCustomSession` instead of nil. Keep safe redirect wrapping intact.

- [ ] **Step 4: Run green test**

Run the same command. Expected: PASS.

### Task 5: Stop Android Injected Auth Over-Close

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- Test: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [ ] **Step 1: Add failing shared-auth close test**

Create a close-counting `AuthSessionRefreshing` that also implements `AutoCloseable`. Inject it into a borrowed or test client, call `client.close()`, and assert the auth session close count stays zero.

- [ ] **Step 2: Run red test**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
./gradlew --no-daemon test --tests 'com.mavio.network.NetworkPipelineTest'
```

Expected: FAIL because close currently closes injected auto-closeable auth.

- [ ] **Step 3: Implement borrowed auth ownership**

Remove implicit `(authSession as? AutoCloseable)?.close()` for injected sessions. If an internal constructor needs ownership later, add an internal explicit `ownsAuthSession` flag defaulting to false.

- [ ] **Step 4: Run green test**

Run the same Gradle command. Expected: PASS.

### Task 6: Submission Boundary Cleanup

**Files:**
- Modify/stage related iOS runner, fixture, workflow, and docs files.
- Modify/stage related Android Gradle, fixture, workflow, and submodule files.

- [ ] **Step 1: Inspect four repo statuses**

Run `git status --short` in:

```bash
/Users/leoqin/Developer/Mavio/mavio_ios
/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork
/Users/leoqin/Developer/Mavio/mavio_android
/Users/leoqin/Developer/Mavio/mavio_android/mavio-network
```

- [ ] **Step 2: Stage coherent boundaries**

Stage only files that belong to the network remediation. Keep unrelated local issue backlog files untracked unless explicitly part of this remediation.

- [ ] **Step 3: Verify clean submission checks**

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
ruby Scripts/validate-network-ci-config.rb
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh
git diff --check
git diff --cached --check

cd /Users/leoqin/Developer/Mavio/mavio_android
Scripts/validate-gradle-wrapper.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh
git diff --check
git diff --cached --check
```

Expected: all commands pass.

### Task 7: Final Verification and Review

**Files:**
- No planned code changes.

- [ ] **Step 1: Run targeted tests**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkErrorBackendTests|NetworkPipelineTests|RuntimeContractFixtureTests'
swift test --package-path Tools/MavioBackendSmoke --filter DisposableAccountTests

cd /Users/leoqin/Developer/Mavio/mavio_android/mavio-network
./gradlew --no-daemon test --tests 'com.mavio.network.NetworkPipelineTest'
```

- [ ] **Step 2: Run multi-agent review**

Dispatch read-only agents for iOS runtime/privacy, Android ownership/runtime, parity, and CI boundary.

- [ ] **Step 3: Fix any confirmed regressions**

Use another TDD cycle for confirmed issues. Do not fix URL/host/path/baseURL input-defense-only findings.
