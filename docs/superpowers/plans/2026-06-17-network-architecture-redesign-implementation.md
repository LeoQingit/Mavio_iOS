> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/plans/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

# Network Architecture Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement the green `Endpoint<Response>` based `MavioNetwork` architecture from `docs/superpowers/specs/2026-06-17-network-architecture-redesign.md`.

**Architecture:** Replace the old `NetworkRequest` and standalone upload API with one endpoint descriptor, one destination/auth model, one task model, and one client pipeline. Mavio and external destinations are separated by type so external requests cannot receive Mavio auth, headers, refresh, `.unauthorized`, or backend-envelope parsing.

**Tech Stack:** Swift, Foundation, XCTest, local Swift Package `MavioNetwork`, green host app `Mavio.xcodeproj`.

---

## Task 1: Endpoint Model And Safe Mavio Paths

**Files:**
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Core/Endpoint.swift`
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkDestination.swift`
- Replace `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadRequest.swift` with `Core/NetworkTask.swift`
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Core/ResponseDecoder.swift`
- Add tests in `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointModelTests.swift`

- [ ] Write tests for `MavioPath.dynamic` normalization and invalid URL rejection.
- [ ] Write tests for fixed enum conversion through `MavioPathConvertible`.
- [ ] Write tests that an `Endpoint<Data>` can express an external GCS upload through `NetworkTask.uploadData`.
- [ ] Implement the model types only; do not wire execution yet.
- [ ] Run `swift test --filter EndpointModelTests`.

## Task 2: Unified Session And Request Preparation

**Files:**
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Create `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+Headers.swift`
- Add tests in `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`

- [ ] Write tests proving `.external` requests do not include Mavio headers or Authorization.
- [ ] Write tests proving `.mavio(auth: .refreshable)` includes Mavio client headers and Authorization.
- [ ] Write tests proving `.mavio(auth: .none)` omits Authorization while keeping Mavio client headers.
- [ ] Implement request preparation and `NetworkSession` adapter.
- [ ] Run `swift test --filter EndpointPreparationTests`.

## Task 3: Unified Pipeline, Upload, Decode, And Destination-Aware Errors

**Files:**
- Replace `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+Execution.swift`
- Replace `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+FailureHandling.swift`
- Remove `Packages/MavioNetwork/Sources/MavioNetwork/Upload/UploadClient.swift`
- Add tests in `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] Write tests for `.rawData`, `.empty`, `.json`, and `.custom` response decoders.
- [ ] Write tests that `.custom` missing required headers throws instead of falling back.
- [ ] Write tests for external `401` and external backend-shaped JSON mapping to `.httpStatus`.
- [ ] Write tests for Mavio non-401 backend envelope mapping to `.backend`.
- [ ] Write tests for upload `308` success only under `.gcsResumableChunk`.
- [ ] Implement the unified pipeline.
- [ ] Run `swift test --filter NetworkPipelineTests`.

## Task 4: Mavio Auth Refresh Semantics

**Files:**
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+FailureHandling.swift`
- Modify `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift` only if required by the new pipeline API
- Migrate tests in `Packages/MavioNetwork/Tests/MavioNetworkTests/TokenRefreshCoordinatorTests.swift`

- [ ] Write or migrate tests for proactive refresh best-effort behavior.
- [ ] Write or migrate tests for refresh exhaustion notifying `onRefreshFailed()` once.
- [ ] Write or migrate tests for `.mavio(auth: .noRefresh)` not refreshing on `401`.
- [ ] Write or migrate tests for `.mavio(auth: .none)` omitting token and not refreshing.
- [ ] Implement auth policy handling in the pipeline.
- [ ] Run `swift test --filter TokenRefreshCoordinatorTests`.

## Task 5: Green Host Wiring

**Files:**
- Modify `Mavio/Networking/NetworkClient.swift`
- Modify `Mavio/Networking/NetworkCore.swift`
- Modify `Mavio/Networking/NetworkTypeAliases.swift`
- Modify `Mavio/Networking/AppTokenProvider.swift`
- Modify `Mavio/Requests/GCSRequests.swift`
- Modify `Mavio/Requests/GeminiUploadRequests.swift`
- Modify `MavioTests/NetworkWiringTests.swift`

- [ ] Rewrite host facades to expose `send(_ endpoint:progress:)` only.
- [ ] Rewrite token refresh to use `Endpoint<Token>` and `MavioCorePath.refreshToken`.
- [ ] Rewrite GCS/Gemini request factories as `Endpoint` values with `.external`.
- [ ] Remove old package and host references to removed surface.
- [ ] Run host wiring tests through Xcode.

## Task 6: Final Verification And Review

**Files:**
- Verify all changed files.

- [ ] Run removed-surface scan with `rg`.
- [ ] Run `swift test` in `Packages/MavioNetwork`.
- [ ] Run `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' CODE_SIGNING_ALLOWED=NO`.
- [ ] Run final spec-compliance review against `docs/superpowers/specs/2026-06-17-network-architecture-redesign.md`.
- [ ] Run final code-quality review.

---

## Self-Review

- Spec coverage: all core spec sections map to Tasks 1-6.
- Placeholder scan: no TODO/TBD placeholders.
- Type consistency: endpoint, destination, task, decoder, session, auth, and error names match the spec.
