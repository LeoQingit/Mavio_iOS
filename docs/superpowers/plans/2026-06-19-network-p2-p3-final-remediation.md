# Network P2/P3 Final Remediation Implementation Plan

> **Status 2026-06-19:** Implemented and verified. Keep this plan as execution/audit record; do not treat unchecked work as pending.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Close all remaining P2/P3 findings from the second strict MavioNetwork review.

**Architecture:** Keep security invariants at construction boundaries, convert large response bodies into bounded value objects before async suspension, and make public configuration surfaces immutable and Sendable. App wiring gets a small internal factory seam only for deterministic tests.

**Tech Stack:** Swift, XCTest, SwiftPM package tests, Xcode app tests.

---

### Task 1: Lock Mavio Base URL Path Invariants

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkEnvironment.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`

- [x] Add failing XCTest cases proving `NetworkEnvironment` rejects `/../api`, `/v1/%2e%2e`, `/%2E`, and preserves valid `/v1`.
- [x] Implement a shared segment validator in `NetworkEnvironment` that inspects both raw and percent-decoded path segments.
- [x] Run `swift test --package-path Packages/MavioNetwork --filter EndpointPreparationTests/testNetworkEnvironmentRejectsPollutedBaseURL`.

### Task 2: Bound Error Context Before Refresh Awaits

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkError.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkErrorBackendTests.swift`

- [x] Add failing tests for oversized 401 refresh handling that assert only capped body data leaves the failure classifier.
- [x] Add failing tests for malicious backend `code` values with newlines and very long text in `diagnosticSummary`.
- [x] Refactor 401 handling so raw `Data` is converted into `UnauthorizedFailureBody` before any async refresh path and the original `Data` is not passed further.
- [x] Sanitize backend codes in diagnostic summaries by replacing controls/whitespace runs and truncating to a short bound.
- [x] Run targeted auth and backend error tests.

### Task 3: Harden Session And Concurrency Public API

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/ProxymanDelegate.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkTask.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Update call sites in `Mavio/Networking/NetworkClient.swift` if needed.

- [x] Add failing source/API probes proving `SessionConfiguration` and `UploadOptions` stored properties are not public mutable vars, and `ManagedURLSession(urlSession:)` is not public.
- [x] Change `SessionConfiguration` to immutable `Sendable`; move delegate/queue to `makeCustomSession` parameters.
- [x] Make `ManagedURLSession(urlSession:)` internal and keep public ownership through `makeCustomSession`.
- [x] Make `ProxymanDelegate.isDebugMode` immutable.
- [x] Make `UploadOptions.progressCallbackQueue` immutable.
- [x] Run package tests and strict concurrency probe with warnings as errors.

### Task 4: Add App Wiring Factory Seam And Facade Refresh Failure Coverage

**Files:**
- Modify: `Mavio/Networking/NetworkClient.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [x] Add failing app wiring tests for shared dependency construction and public `MavioAPIClient.refreshTokenIfNeeded()` refresh failure behavior.
- [x] Add internal `MavioAPIClient.Dependencies` and `makeClient(dependencies:)` seam.
- [x] Keep public API unchanged except previously accepted breaking changes from package surfaces.
- [x] Run `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests` when simulator is available.

### Task 5: Clean Historical Docs And Strengthen Scans

**Files:**
- Modify: `docs/superpowers/specs/*.md`
- Modify: `docs/superpowers/plans/*.md`
- Modify: `docs/superpowers/issues/*.md`
- Test/update: relevant XCTest source scans in `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add line-1 superseded banners to historical specs/plans/issues.
- [x] Include `docs/superpowers/plans` in stale-symbol scan guidance.
- [x] Strengthen public API source probes for raw URLSession exposure.
- [x] Run stale-symbol scans over package, app, tests, notes, specs, plans, and issues.

### Task 6: Final Verification And Review

**Files:** all touched files.

- [x] Run `swift test --package-path Packages/MavioNetwork`.
- [x] Run strict concurrency probe: `swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors`.
- [x] Run app wiring tests if simulator is available.
- [x] Dispatch final code review subagent for spec compliance and code quality.
- [x] Fix any P1/P2/P3 review findings.
