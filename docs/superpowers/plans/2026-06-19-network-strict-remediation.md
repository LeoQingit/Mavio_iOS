> **Superseded 2026-06-19:** Use `docs/superpowers/plans/2026-06-19-network-p2-p3-final-remediation.md` as the active implementation plan. This strict-remediation plan is retained only for audit history.

# MavioNetwork Strict Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close every P1-P3 finding from the strict review pass using breaking green-engineering changes where safety requires them.

**Architecture:** The implementation removes compatibility surfaces that bypass invariants, then rebuilds narrow explicit APIs around owned sessions, validated external destinations, bounded diagnostics, and cooperative cancellation. Each task is a vertical slice with tests, implementation, and review before the next task.

**Tech Stack:** Swift Package Manager, XCTest, Xcode iOS simulator tests, local markdown issue tracking.

---

## Task 1: Session Ownership And Cookie-Safe Defaults

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing tests**

Add tests proving `URLSessionNetworkSession` has no `.shared` default, `ManagedURLSession` deinit invalidates delegate ownership, and app/package clients retain managed owners.

- [ ] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: compile/test failure before API changes.

- [ ] **Step 3: Implement green session API**

Remove `urlSession: URLSession = .shared` and ignored `isDebugMode` from `URLSessionNetworkSession.init`. Add `init(managedSession:)`, keep explicit `init(urlSession:)`, add `ManagedURLSession.deinit { urlSession.invalidateAndCancel() }`, and migrate app/package wiring.

- [ ] **Step 4: Verify**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

## Task 2: Pipeline Cancellation And Progress Relay

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/ResponseDecoder.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing cancellation tests**

Cover pre-cancelled `send` avoiding the session, cancellation after non-cooperative 401 avoiding refresh/retry, cancellation after refresh success avoiding retry, queued progress not firing after cancellation, and custom decoder `CancellationError` preserving cancellation.

- [ ] **Step 2: Verify RED**

Run targeted tests and confirm the current implementation fails.

- [ ] **Step 3: Implement cancellation checks**

Add `Task.checkCancellation()` at send/execute entry and after awaited phases. Preserve cancellation in `ResponseDecoder.decode` and `decodeAndLogFailure`. Replace async progress queue wrapper with a request-scoped relay that ignores callbacks after cancellation/completion.

- [ ] **Step 4: Verify**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointAuthPolicyTests|NetworkPipelineTests'
```

## Task 3: Bounded Error Metadata And Safe User Messages

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing retention tests**

Cover arbitrary cap bypass removal, negative cap safety if any internal cap helper remains, oversized backend `detail` not retained, `localizedDescription` not exposing backend `msg`, diagnostic original/retained byte counts, and oversized 401 data not carried through refresh/retry as raw `Data`.

- [ ] **Step 2: Verify RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'NetworkErrorBackendTests|EndpointAuthPolicyTests|NetworkPipelineTests'
```

- [ ] **Step 3: Implement safe error model**

Remove public arbitrary-cap construction, bound backend decode metadata for oversized bodies, make `localizedDescription` generic for backend/unauthorized, emit original and retained body bytes, and pass `RetainedResponseBody` through unauthorized refresh failure paths.

- [ ] **Step 4: Verify**

Run the targeted test command again.

## Task 4: Request Boundary Hardening

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkEnvironment.swift`
- Modify: `Mavio/Requests/GCSRequests.swift`
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
- Test: package endpoint/preparation/pipeline tests
- Test: `MavioTests/NetworkWiringTests.swift`

- [ ] **Step 1: Write failing boundary tests**

Cover Mavio header denylist, polluted base URL rejection, raw external URL construction removal/validation, generic external HTTPS rejection for `http`, user info and fragments, exact GCS/Gemini host checks, and polluted upload URL rejection.

- [ ] **Step 2: Verify RED**

Run package and wiring targeted tests.

- [ ] **Step 3: Implement validated boundaries**

Introduce `ExternalDestination`, migrate `NetworkDestination.external`, validate `NetworkEnvironment`, broaden Mavio header denylist, and restrict upload validators to exact known hosts.

- [ ] **Step 4: Verify**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter 'EndpointModelTests|EndpointPreparationTests|NetworkPipelineTests'
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

## Task 5: App Wiring, Regression Tests, And Docs

**Files:**
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `docs/MavioNetworkWiringNotes.md`
- Modify: stale docs under `docs/superpowers/specs` and `docs/superpowers/issues`

- [ ] **Step 1: Write failing wiring/regression tests**

Add tests for `MavioAPIClient.shared` construction seam and `refreshTokenIfNeeded()` refresh failure not notifying `onRefreshFailed()`.

- [ ] **Step 2: Verify RED**

Run package and wiring targeted tests.

- [ ] **Step 3: Implement wiring seam and docs cleanup**

Expose an internal app client factory for tests, update reconnect notes to `MavioAPIClient.send`, mark stale specs/issues as archived/superseded, and make doc symbol scans deterministic.

- [ ] **Step 4: Verify**

Run targeted package and app tests plus docs grep.

## Task 6: Final Verification And Review

**Files:**
- Verify all active package/app source, tests, and current docs.

- [ ] **Step 1: Full package test**

```bash
swift test --package-path Packages/MavioNetwork
```

- [ ] **Step 2: App wiring test**

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests
```

- [ ] **Step 3: Removed symbol scan**

```bash
rg -n "URLSessionNetworkSession\\(\\)|isDebugMode: environmentProvider.environment.isDebug|RetainedResponseBody\\([^\\n]*maxRetainedByteCount|NetworkCore\\.send|gcsResumableChunk|public enum ResponseDecoder" Packages/MavioNetwork Mavio MavioTests docs/MavioNetworkWiringNotes.md docs/superpowers/specs docs/superpowers/plans docs/superpowers/issues
```

- [ ] **Step 4: Final review**

Dispatch final spec and code-quality reviewers. No P0/P1/P2 findings may remain.
