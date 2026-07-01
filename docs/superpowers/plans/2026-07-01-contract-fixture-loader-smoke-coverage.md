# Contract Fixture Loader Smoke Coverage Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Ensure both platform loader smoke tests cover every shared contract fixture and reject empty or accidentally truncated fixture files.

**Architecture:** Update only test files. Reuse the current fixture loaders and add explicit minimum case counts matching the current shared fixtures.

**Tech Stack:** Swift XCTest, Kotlin/JUnit, shared JSON fixtures.

## Execution Status

Complete as of 2026-07-01. See `docs/superpowers/issues/2026-07-01-contract-fixture-loader-smoke-coverage.md` for RED/GREEN evidence and completion notes.

---

### Task 1: Strengthen Loader Smoke Tests

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/ContractFixtureLoaderTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`

- [x] **Step 1: Write failing iOS loader assertion**

Add explicit minimum case counts for all eight `ContractFixtureName` values and assert `fixture.cases.count >= minimum`.

- [x] **Step 2: Write failing Android loader assertion**

Extend `minimumCaseCounts` to include `retry-idempotency.json`, `retry-http-status.json`, and `decoder-error-mapping.json`.

- [x] **Step 3: Verify RED where current smoke is incomplete**

Before all final expected counts are present, run focused loader tests and confirm at least one side fails because the new expected coverage does not match the current smoke test shape.

- [x] **Step 4: Complete minimum-count maps**

Use current fixture counts:

```text
decoder-error-mapping.json: 8
form-encoding.json: 2
header-policy.json: 4
query-encoding.json: 5
redirect-policy.json: 5
retry-http-status.json: 13
retry-idempotency.json: 4
ssrf-hosts.json: 11
```

- [x] **Step 5: Run focused tests**

```bash
swift test --package-path Packages/MavioNetwork --filter ContractFixtureLoaderTests
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*ContractFixtureLoaderTest'
```

- [x] **Step 6: Close issue and commit**

Update issue completion notes and commit only the scoped test and tracking files.
