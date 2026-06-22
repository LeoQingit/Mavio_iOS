> **Superseded 2026-06-19:** Use `docs/superpowers/plans/2026-06-19-network-p2-p3-final-remediation.md` as the active implementation plan. This earlier hardening plan is retained only for audit history.

# MavioNetwork P2/P3 Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove all remaining P2/P3 risks from the strict MavioNetwork review.

**Architecture:** Apply four vertical hardening slices: request trust boundaries, cancellation side effects, lifecycle/error payload ownership, and logging/progress/docs cleanup. Prefer breaking API cleanup over compatibility wrappers.

**Tech Stack:** Swift, Foundation URLSession, XCTest, local Swift Package `Packages/MavioNetwork`, host app tests in `MavioTests`.

---

## File Structure

- `Mavio/Requests/GCSRequests.swift`: strict GCS upload URL validator.
- `Mavio/Requests/GeminiUploadRequests.swift`: strict Gemini upload URL validator.
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`: external header denylist and cookie handling.
- `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`: cancellation checks, 401 metadata, log redaction, duplicate retry-log suppression.
- `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`: managed session API, direct upload cancellation, progress reporter cancellation.
- `Packages/MavioNetwork/Tests/MavioNetworkTests/*.swift`: package regression tests.
- `MavioTests/NetworkWiringTests.swift`: app wiring and upload URL validation tests.
- `docs/superpowers/**`: current plan/issues and superseded banners on stale historical docs.

### Task 1: Request Boundary Hardening

**Files:**
- Modify: `Mavio/Requests/GCSRequests.swift`
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Test: `MavioTests/NetworkWiringTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add failing tests for encoded slash, backslash, controls, and dot-segment upload URLs.
- [x] Add failing tests proving external requests strip ambient headers, arbitrary `X-Forwarded-*`, and keep explicit `Authorization`.
- [x] Add failing tests proving external requests set `httpShouldHandleCookies = false`.
- [x] Add failing test proving known upload path tokens are redacted from logs.
- [x] Implement strict percent-encoded upload path validation.
- [x] Implement external header denylist and cookie handling disablement.
- [x] Implement upload path log redaction.
- [x] Run focused tests and then package tests.

### Task 2: Cancellation Semantics

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add failing test proving a refresh provider that cancels the current task before throwing does not trigger `onRefreshFailed()`.
- [x] Add failing test proving a decoder that cancels the current task before returning causes `send` to throw `CancellationError`.
- [x] Add failing tests proving pre-cancelled direct upload does not emit progress or missing-file fallback.
- [x] Add cancellation checks before refresh-failure reporting and after decoder return.
- [x] Add direct upload cancellation checks and reporter cancellation.
- [x] Run focused tests and then package tests.

### Task 3: Lifecycle and Unauthorized Metadata

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `MavioTests/NetworkWiringTests.swift`

- [x] Add failing source/API tests proving `ManagedURLSession.urlSession` is not public and `configuration` remains inspectable.
- [x] Add failing test proving oversized Mavio `401` backend summary is decoded from original bytes while retained body is truncated.
- [x] Make raw `urlSession` internal and expose public `configuration`.
- [x] Build unauthorized failure metadata before refresh awaits and use decoded summary when constructing `.unauthorized`.
- [x] Update app/package tests and wiring to the new API.
- [x] Run focused tests and then package tests.

### Task 4: Retry Logs, Progress Retention, and Docs

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `docs/superpowers/specs/*.md`
- Modify: `docs/superpowers/plans/*.md`
- Modify: `docs/superpowers/issues/*.md`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add failing test proving retry terminal failure is logged once for the retry attempt and not duplicated by the parent attempt.
- [x] Add failing test proving queued progress after cancellation does not retain/call the user closure.
- [x] Wrap already-logged retry errors internally and unwrap at the outer boundary.
- [x] Make progress reporter cancel release its progress closure before queued callbacks drain.
- [x] Move superseded banners to the first lines of stale historical docs/plans/issues that mention removed APIs.
- [x] Run focused tests, package tests, app wiring tests, and stale-symbol grep.

### Task 5: Final Review

**Files:**
- Inspect all changed files.

- [x] Run `swift test --package-path Packages/MavioNetwork`.
- [x] Run `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests` when simulator tooling is available.
- [x] Run grep checks for stale public raw session and stale unsuperseded removed APIs.
- [x] Perform spec compliance review.
- [x] Perform code quality review.
