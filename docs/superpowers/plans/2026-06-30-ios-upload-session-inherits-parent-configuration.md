# iOS Upload Session Inherits Parent Configuration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Preserve parent iOS URLSession runtime policy on dedicated upload sessions while retaining upload-optimized timeout profiles.

**Architecture:** Change only `URLSessionNetworkSession.makeUploadSession(configuration:)` in the iOS package. The upload session remains per-upload; the selected upload `SessionConfiguration` supplies timeout values, and parent `URLSessionConfiguration` supplies stable runtime policy.

**Tech Stack:** Swift Package Manager, XCTest, Foundation `URLSessionConfiguration`.

---

### Task 1: Upload Session Parent Policy Inheritance

**Files:**
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- Modify: `Packages/MavioNetwork/Sources/MavioNetwork/Session/NetworkSession.swift`

- [ ] **Step 1: Write the failing test**

Add a test that creates a parent managed session with non-default connectivity, TLS, cache, cookie, and protocol-class policy, then asserts `makeUploadSession(configuration: .largeFileUploadOptimized)` preserves those parent values while using `.largeFileUploadOptimized` timeouts.

- [ ] **Step 2: Run focused RED**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testUploadSessionInheritsParentConfigurationAndAppliesUploadTimeouts
```

Expected: FAIL because current upload session only copies `protocolClasses`.

- [ ] **Step 3: Implement minimal inheritance**

In `makeUploadSession(configuration:)`, copy parent policy into the upload configuration and then re-apply `configuration.timeoutIntervalForRequest` and `configuration.timeoutIntervalForResource`.

- [ ] **Step 4: Run focused GREEN**

Run the same focused Swift package test and confirm it passes.

- [ ] **Step 5: Run iOS package regression**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests
```

Expected: all `NetworkPipelineTests` pass.

### Task 2: Close Issue and Commit

**Files:**
- Modify: `docs/superpowers/issues/2026-06-30-ios-upload-session-inherits-parent-configuration.md`

- [ ] **Step 1: Mark acceptance criteria complete**

Record RED/GREEN verification and set `Status: complete`.

- [ ] **Step 2: Commit package and root changes**

Commit the iOS package first, then commit the root issue/submodule-pointer update.
