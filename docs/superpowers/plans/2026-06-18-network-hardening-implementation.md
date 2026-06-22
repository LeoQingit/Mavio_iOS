> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-p2-p3-final-remediation.md`, `docs/superpowers/plans/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/plans/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

# Network Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the concrete MavioNetwork issues found in architecture review while keeping the current typed endpoint architecture.

**Architecture:** Preserve `Endpoint<Response> + NetworkDestination + NetworkTask + NetworkSession`. Add sharper pipeline semantics for cancellation, refresh, logging, and upload progress; keep vendor-specific Gemini/GCS rules in request modules rather than migrating to Moya.

**Tech Stack:** Swift 5.10, Foundation, XCTest, local Swift Package `MavioNetwork`, host app source under `Mavio/`.

---

## Task 1: External Upload Response Semantics

**Files:**
- Modify: `Mavio/Requests/GeminiUploadRequests.swift`
- Modify: `Mavio/Requests/GCSRequests.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] Write a failing test proving `GeminiUploadInitResponse.uploadURL(from:)` handles `X-Goog-Upload-URL` through case-insensitive lookup.
- [ ] Write a failing test proving GCS check-range distinguishes `308 incomplete`, `200/201 complete`, and unknown responses.
- [ ] Implement the Gemini header lookup with `HTTPURLResponse.value(forHTTPHeaderField:)`.
- [ ] Replace GCS `range: String?` ambiguity with an explicit status while keeping `uploadedBytes` compatibility for incomplete ranges.
- [ ] Run the relevant host wiring tests where possible, and run package tests to ensure package behavior is unchanged.

## Task 2: Upload Session And Progress Contract

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] Write a failing test proving cancellation thrown by a `NetworkSession` is propagated as cancellation.
- [ ] Write a failing test for progress clamping to `0...1`.
- [ ] Implement cancellation rethrow in `URLSessionNetworkSession`.
- [ ] Avoid creating a progress URLSession when no progress handler is provided.
- [ ] Invalidate temporary progress sessions after upload completes.
- [ ] Put upload debug trust bypass behind `#if DEBUG`.
- [ ] Clamp progress values and guarantee a final `1.0` callback after successful upload when a progress handler exists.
- [ ] Run `swift test --filter NetworkPipelineTests`.

## Task 3: Auth Refresh Semantics

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [ ] Write a failing test proving a refreshed token returned by `refreshToken()` is used for the retry even if `currentToken()` still returns the old token.
- [ ] Write a failing test proving a transient refresh `NetworkError.requestFailed` does not call `onRefreshFailed()`.
- [ ] Write a failing test proving proactive refresh failure is not repeated after the same request later receives a 401.
- [ ] Write a failing test proving cancellation during refresh is propagated and not retried.
- [ ] Add an authorization token override to request preparation.
- [ ] Classify refresh failures before calling `onRefreshFailed()`.
- [ ] Reuse proactive refresh failure context on 401 instead of starting a second refresh cycle.
- [ ] Run `swift test --filter EndpointAuthPolicyTests` and `swift test --filter TokenRefreshCoordinatorTests`.

## Task 4: Header Policy And Logging

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Mavio/Networking/NetworkCore.swift`

- [ ] Write a failing test proving `.mavio(auth: .none)` cannot smuggle an explicit `Authorization` header.
- [ ] Write a failing test proving `.external` can still use explicit `Authorization` headers.
- [ ] Write a failing test proving network logs redact `Authorization`.
- [ ] Protect Mavio `Authorization` from endpoint header overrides.
- [ ] Emit request, response, and failure logs through `NetworkLogging`.
- [ ] Remove unconditional app-side `print` logging from `NetworkCore`.
- [ ] Run `swift test --filter EndpointPreparationTests` and `swift test --filter NetworkPipelineTests`.

## Task 5: App Facade Cleanup

**Files:**
- Modify: `Mavio/Networking/NetworkClient.swift`
- Modify: `MavioTests/NetworkWiringTests.swift`

- [ ] Write or update host wiring test expectations for token refresh naming.
- [ ] Make `refreshTokenIfNeeded()` respect `isTokenNearlyExpired()` and return the current token when no refresh is needed.
- [ ] Keep the old method name for compatibility during this pass; avoid a broader app DI rewrite.
- [ ] Run source-level checks and package tests.

## Task 6: Final Review And Verification

**Files:**
- Verify all modified files.

- [ ] Run `swift test` in `Packages/MavioNetwork`.
- [ ] Run `rg -n "print\\(|TODO|TBD|Authorization" Mavio Packages/MavioNetwork MavioTests` and inspect hits for intentional usage.
- [ ] Dispatch a spec compliance review subagent against this plan and design.
- [ ] Dispatch a code quality review subagent over the final diff.
- [ ] Summarize any host tests that could not run because this workspace is not a full Xcode execution environment.

---

## Self-Review

- Spec coverage: all findings from the Moya/network architecture review map to Tasks 1-6.
- Placeholder scan: no TBD/TODO placeholders are present.
- Type consistency: all referenced types already exist or are introduced explicitly by their task.
- Scope check: no Moya migration or broad app container rewrite is included in this pass.
