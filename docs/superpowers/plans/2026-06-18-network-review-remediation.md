> Superseded historical plan. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/plans/2026-06-19-network-p2-p3-final-remediation.md`, `docs/superpowers/plans/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/plans/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

# Network Review Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix all confirmed P0-P2 issues from the Claude network review without migrating to Moya.

**Architecture:** Keep the typed endpoint pipeline. Treat external URLs as opaque, expose intentional refresh coordination sharing, move decoder safety to constrained factories, and harden session/progress/JSON boundaries with focused tests.

**Tech Stack:** Swift, Foundation, XCTest, local Swift package `MavioNetwork`, host app target `Mavio`.

---

## Local Issue Slices

The `to-issues` skill cannot publish tickets here because no issue tracker configuration exists. These local slices are the executable issue breakdown:

1. **AFK:** Preserve signed external URL query bytes.
2. **AFK:** Make refresh coordination sharing explicit and cover missing auth tests.
3. **AFK:** Convert `ResponseDecoder` to constrained factories.
4. **AFK:** Harden progress/session queues and JSON integer precision.
5. **AFK:** Final multi-agent review and verification.

## Task 1: Preserve External URL Query Bytes

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/PreparedRequest.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointPreparationTests.swift`

- [ ] **Step 1: Write failing test**

Add a test that prepares an external endpoint whose URL includes `%2F` in `X-Goog-Credential` and `upload_id`. Assert `prepared.urlRequest.url?.absoluteString` remains byte-for-byte equal when no endpoint query items are added.

- [ ] **Step 2: Verify red**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter EndpointPreparationTests/testExternalEndpointPreservesEncodedSignedQueryItems
```

Expected: failure showing `%2F` changed to `/`.

- [ ] **Step 3: Implement**

Change `.external` URL building so an external endpoint with no added `queryItems` returns the original URL. If added query items exist, append only the new encoded items to the existing `percentEncodedQuery` without parsing the existing query.

- [ ] **Step 4: Verify green**

Run the same filtered test, then all `EndpointPreparationTests`.

## Task 2: Refresh Coordination And Missing Auth Coverage

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Auth/TokenRefreshCoordinator.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/EndpointAuthPolicyTests.swift`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`

- [ ] **Step 1: Write failing tests**

Add tests for:
- proactive refresh success sends the request with the new token;
- two separate failed refresh flights each call `onRefreshFailed()` once;
- two `NetworkClient` instances can share one injected coordinator and collapse concurrent refresh;
- external upload `401` returns `.httpStatus`, not `.unauthorized`.

- [ ] **Step 2: Verify red where behavior is missing**

Run filtered tests. Existing missing coverage should fail for shared public coordinator because public injection does not exist.

- [ ] **Step 3: Implement**

Expose `TokenRefreshCoordinator` as a public dependency type with a public initializer, while keeping waiter internals private. Add a public `NetworkClient` initializer that accepts `refreshCoordinator`.

- [ ] **Step 4: Verify green**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter EndpointAuthPolicyTests
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests
```

## Task 3: Constrain ResponseDecoder Factories

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/ResponseDecoder.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift`
- Modify: package and host tests that pattern-match public decoder enum cases.

- [ ] **Step 1: Write compile-facing tests**

Add positive tests proving `.json()` works for `Decodable`, `.rawData` works for `Data`, `.empty` works for `EmptyResponse`, and `.custom` works for header-aware decoding.

- [ ] **Step 2: Verify current shape is still too broad**

Document that the existing public enum allows misuse; the implementation change is the red/green boundary because the bad code cannot live in the test suite once compile-time rejection is enforced.

- [ ] **Step 3: Implement**

Convert `ResponseDecoder<Response>` from a public enum to a public struct with internal decode closure and body-only flag. Add:

```swift
public static func custom(_ decoder: @escaping @Sendable (HTTPURLResponse, Data) throws -> Response) -> Self
public extension ResponseDecoder where Response: Decodable { static func json(_ factory: JSONDecoderFactory = .default) -> Self }
public extension ResponseDecoder where Response == Data { static var rawData: Self }
public extension ResponseDecoder where Response == EmptyResponse { static var empty: Self }
```

- [ ] **Step 4: Migrate call sites**

Replace pattern matches on `.custom` with a test helper that calls `decoder.decode(...)`. Replace enum-switch assertions with behavior assertions.

- [ ] **Step 5: Verify green**

Run package tests and Xcode host tests.

## Task 4: Session, Progress, And JSONValue Boundaries

**Files:**
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/SessionConfiguration.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Core/JSONValue.swift`
- Modify: related package tests.

- [ ] **Step 1: Write failing tests**

Add tests for:
- default custom session delegate queue is not `OperationQueue.main`;
- progress can be delivered on a caller-supplied queue;
- `JSONValue` preserves `UInt64.max` as an unsigned integer and re-encodes it without `Double` precision loss.

- [ ] **Step 2: Implement**

Add `progressCallbackQueue` to `UploadOptions` with default `nil`, wire it through `UploadProgressReporter`, and make `SessionConfiguration.defaultDelegateQueue()` return a named non-main serial `OperationQueue`.

Add `case uint(UInt64)` to `JSONValue` and decode `UInt64` after `Int` but before `Double`.

- [ ] **Step 3: Verify green**

Run:

```bash
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests
swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkErrorBackendTests
```

## Task 5: Final Review And Verification

**Files:**
- Review all modified files.

- [ ] Dispatch spec compliance review.
- [ ] Dispatch code quality review.
- [ ] Fix all Critical/Important findings.
- [ ] Run final package tests, Xcode tests, and sensitive-string scan.

## Environment Limits

`openspec-apply-change`, issue publishing, commits, and PR creation are unavailable in this workspace because there is no `.openspec`, issue tracker config, or `.git` repository.

## Self-Review

- Spec coverage: every confirmed P0-P2 issue maps to a task.
- Placeholder scan: no unresolved TBD/TODO markers.
- Scope check: this is a single package/app-network remediation, not a Moya migration.
