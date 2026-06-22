# Network Header And Logging Review Remediation Implementation Plan

> **Status 2026-06-19:** Implemented and verified. Keep this plan as execution/audit record; do not treat checkbox items as pending work.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Close the latest strict review P2/P3 findings in MavioNetwork.

**Architecture:** Keep input security at construction/rendering boundaries: user-provided header names are validated before merging, log event strings are sanitized at description rendering, and source probes protect managed session ownership. No compatibility shim is added for malformed input.

**Tech Stack:** Swift, XCTest, SwiftPM package tests, Xcode app wiring tests.

---

### Task 1: Reject Malformed Endpoint Header Names

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`

- [x] Add failing tests proving malformed Mavio headers (`Authorization `, `Cookie `, `X-Forwarded-For\t`, `Proxy-Authorization:`) are absent from prepared requests while a valid custom header remains.
- [x] Add failing tests proving malformed external ambient headers are absent and explicit valid `Authorization` for external destinations remains.
- [x] Implement header field-name validation in `HeaderFields` before exclusion checks and before insertion.
- [x] Run `swift test --package-path Packages/MavioNetwork --filter EndpointPreparationTests`.

### Task 2: Sanitize NetworkLogEvent Description

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Support/NetworkLogging.swift`
- Test: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add a failing test constructing `NetworkLogEvent` with CR/LF/tab/control characters and pseudo-field payloads in public string fields, asserting `description` is one line with no control characters or separate fake field tokens.
- [x] Implement a private description sanitizer used for `requestID`, `method`, `url`, `errorCategory`, and `message`; it folds whitespace/control runs to `_`, trims leading/trailing `_`, and renders `message` as `message=<sanitized>`.
- [x] Run `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testNetworkLogEventDescriptionSanitizesPublicStringFields`.

### Task 3: Strengthen ManagedURLSession Raw Session Probe

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [x] Add a source-probe assertion rejecting `public var urlSession: URLSession` in addition to `public let`.
- [x] Run `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testManagedURLSessionDoesNotExposePublicRawURLSessionButExposesConfiguration`.

### Task 4: Final Verification And Review

**Files:** all touched files.

- [x] Run `swift test --package-path Packages/MavioNetwork`.
- [x] Run `swift test --package-path Packages/MavioNetwork -Xswiftc -strict-concurrency=complete -Xswiftc -warn-concurrency -Xswiftc -warnings-as-errors`.
- [x] Run `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests`.
- [x] Run active docs and stale-symbol scans.
- [x] Dispatch final review subagent and fix any P1/P2/P3 findings.
