# Runtime Cancellation, Auth, and Close Follow-up Plan

Status: complete

> **For agentic workers:** Use Subagent-Driven Development and strict TDD. Do not stage or commit.

**Goal:** Close six confirmed P1/P2 runtime defects without changing public API, retry counts, or accepted auth policy.

**Architecture:** Keep fixes at existing arbitration and classification boundaries. iOS tasks are independent. Android decoder and progress tasks are independent; auth and close/drain tasks run sequentially because their tests share broad runtime fixtures.

## Constraints

- The three deferred findings in the design are record-only.
- No URL/host/path/baseURL defense work.
- No GitHub/CI, TLS pinning, JSON replay freezing, arbitrary callback hard deadline, privacy-string, Gemini hard-cap, or accepted-risk policy work.
- Preserve exact fatal and cancellation identity.
- No unbounded retry/re-dispatch loop.
- No stage or commit.

### Task 1: iOS cancellation before URLSession task start

**Files:**
- `Packages/MavioNetwork/Sources/MavioNetwork/Session/ResponseBodyLimitCollector.swift`
- `Packages/MavioNetwork/Tests/MavioNetworkTests/ManagedSessionCollectorPublicationTests.swift`

- [x] Add a deterministic test where cancellation wins after publication and before `resume()`.
- [x] Confirm RED: the URLSession task still resumes.
- [x] Linearize start permission and cancellation under the collector lock.
- [x] Assert no resume, exactly one cancel/unregister, and exactly one cancellation result.
- [x] Run the focused and full collector suites.

### Task 2: iOS cancellation during failure progress drain

**Files:**
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkProgressRelay.swift` only if required by the smallest fix
- `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add a blocked default-progress callback and cancel while a non-cancellation failure is draining.
- [x] Confirm RED: send remains blocked or returns the prior failure.
- [x] Make cancellation revoke/wake the drain and return cancellation promptly.
- [x] Preserve existing success ownership and fatal arbitration tests.

### Task 3: Android transient progress waiter rejection

**Files:**
- `mavio-network/src/main/kotlin/com/mavio/network/session/UploadProgressMailbox.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt` or the narrowest existing mailbox suite

- [x] Add a public-send regression with one waiter-dispatch `RejectedExecutionException` followed by healthy dispatch.
- [x] Confirm RED: send does not complete.
- [x] Add one bounded internal recovery dispatch.
- [x] Assert progress ordering, terminal completion, and no persistent-rejection loop.

### Task 4: Android direct decoder standard wrappers

**Files:**
- `mavio-network/src/main/kotlin/com/mavio/network/core/ResponseDecoder.kt`
- `mavio-network/src/test/kotlin/com/mavio/network/ResponseDecoderTest.kt`

- [x] Add parameterized direct-decode tests for `CompletionException`, `ExecutionException`, and `InvocationTargetException` containing cancellation/fatal.
- [x] Confirm RED: failures are wrapped as `DecodingFailed`.
- [x] Preserve exact nested cancellation/fatal identity before decoder wrapping.
- [x] Keep ordinary wrapped domain errors as `DecodingFailed`.

### Task 5: Android native transient refresh failures

**Files:**
- `mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- relevant focused tests, preferring existing auth suites

- [x] Add reactive, proactive, and manual refresh tests for timeout and unknown-host failures.
- [x] Confirm RED: failure report/session cleanup occurs.
- [x] Apply fatal/cancellation/transient/terminal classification consistently.
- [x] Assert zero terminal report, no session clear, and exact transient failure escape.
- [x] Re-run terminal refresh and old-token 401 controls.

### Task 6: Android concurrent close and closeAndDrain

**Files:**
- `mavio-network/src/main/kotlin/com/mavio/network/core/NetworkClient.kt`
- `mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppAuthSessionCoordinator.kt`
- focused close/drain tests in both modules

- [x] Add deterministic winner/loser tests for success and owned-resource failure.
- [x] Confirm RED: `closeAndDrain()` returns before finalization or misses the failure.
- [x] Publish and join a shared first-close completion outcome.
- [x] Preserve reentrant drain behavior and exactly-once owned cleanup.

### Task 7: Independent review and full verification

- [x] Review each task with a fresh subagent and resolve all P1/P2 findings.
- [x] Run iOS `swift test --package-path Packages/MavioNetwork`.
- [x] Run Android focused suites, `:mavio-network:test`, and app-networking tests/checks.
- [x] Run `git diff --check` in both roots and network modules.
- [x] Update issues and `.superpowers/sdd/progress.md` with exact evidence.

### Task 8: Android full-gate progress follow-up

- [x] Replace the timing/thread-name waiter rejection probe with a deterministic mailbox-level rejection proof while retaining public-send coverage.
- [x] Add a deterministic RED proving ordinary decode/HTTP failure can clear already accepted queued progress.
- [x] Drain accepted nonterminal progress for ordinary failure; preserve cancellation/fatal fast revoke and never emit terminal `1.0` on failure.
- [x] Re-run the two full-gate failures, adjacent progress ownership controls, and the full Android gate.

## Verification Record

- iOS `swift test --package-path Packages/MavioNetwork`: 625 tests, 0 failures.
- Android `:mavio-network:test :mavio-network:check --rerun-tasks`: passed, including required tests and JaCoCo verification.
- Android `:mavio-app-networking:test :mavio-app-networking:check --rerun-tasks`: passed, including required tests and JaCoCo verification.
- Task 8 progress regressions and stable-idle barrier controls passed 20 forced repetitions.
- `git diff --check` passed in both roots and both network-module repositories.
- Final iOS, Android, and cross-platform reviewers reported no remaining P1/P2/P3 findings.
- No files were staged or committed.
