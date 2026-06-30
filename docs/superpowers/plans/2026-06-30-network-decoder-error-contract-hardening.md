# Network Decoder Error Contract Hardening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Lock the accepted decoder/error runtime semantics in shared iOS/Android fixtures without changing production behavior.

**Architecture:** Extend `NetworkContractFixtures/decoder-error-mapping.json` and the existing iOS/Android fixture drivers. The drivers continue using each platform's real `NetworkClient` pipeline with fake transport/session responses. Test-only fixture schema gains optional headers, an optional generated oversized backend body, and optional assertions for backend `detail` presence and retained body metadata.

**Tech Stack:** Swift Package Manager/XCTest, Kotlin/JUnit/Gradle, shared JSON contract fixtures.

---

### Task 1: Shared Decoder/Error Contract Hardening

**Files:**
- Modify: `NetworkContractFixtures/decoder-error-mapping.json`
- Modify: `Packages/MavioNetwork/Tests/MavioNetworkTests/DecoderErrorMappingContractFixtureTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/DecoderErrorMappingContractFixtureTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`
- Modify: `docs/superpowers/issues/2026-06-30-network-decoder-error-contract-hardening.md`

- [x] **Step 1: Extend the shared fixture**

Add these cases to `NetworkContractFixtures/decoder-error-mapping.json`:

```json
{
  "name": "json-decode-ignores-non-json-content-type",
  "mode": "pipeline",
  "destination": "mavio",
  "statusCode": 200,
  "headers": {
    "Content-Type": "text/plain"
  },
  "decoder": "sampleJson",
  "body": "{\"value\":\"ok\"}",
  "expectedOutcome": "success",
  "expectedValue": "ok"
}
```

```json
{
  "name": "json-empty-204-maps-to-decoding-failed",
  "mode": "pipeline",
  "destination": "mavio",
  "statusCode": 204,
  "headers": {
    "Content-Type": "application/json"
  },
  "decoder": "sampleJson",
  "body": "",
  "expectedOutcome": "error",
  "expectedError": {
    "type": "decodingFailed"
  }
}
```

```json
{
  "name": "oversized-backend-summary-drops-detail",
  "mode": "pipeline",
  "destination": "mavio",
  "statusCode": 400,
  "decoder": "empty",
  "bodyGenerator": "oversizedBackendDetail",
  "expectedOutcome": "error",
  "expectedError": {
    "type": "backend",
    "statusCode": 400,
    "backendCode": "HugeDetail",
    "backendMsg": "server controlled message",
    "backendDetailPresent": false,
    "retainedBodyBytes": 262144,
    "bodyTruncated": true
  }
}
```

- [x] **Step 2: Update iOS fixture driver RED**

In `DecoderErrorMappingContractFixtureTests.swift`:

- Make `body` optional and add `bodyGenerator`.
- Add optional `[String: String]` response headers.
- Generate the oversized body for `bodyGenerator == "oversizedBackendDetail"` using a repeated `"sensitive-detail-"` string that makes the body larger than `NetworkError.maxRetainedBodyBytes`.
- Pass fixture headers into `HTTPURLResponse`.
- For backend errors, assert optional `backendDetailPresent`, `retainedBodyBytes`, and `bodyTruncated` when present.

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter DecoderErrorMappingContractFixtureTests
```

Expected: FAIL before the test driver supports the new fixture fields; PASS after the test-only driver is updated.

- [x] **Step 3: Update Android fixture driver RED**

In `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/DecoderErrorMappingContractFixtureTest.kt`:

- Add optional headers map parsing.
- Generate the same oversized backend body for `bodyGenerator == "oversizedBackendDetail"`.
- Pass headers into `CollectedHttpResponse`.
- For backend errors, assert optional `backendDetailPresent`, `retainedBodyBytes`, and `bodyTruncated` when present.

Run:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*DecoderErrorMappingContractFixtureTest' --rerun-tasks
```

Expected: FAIL before the test driver supports the new fixture fields; PASS after the test-only driver is updated.

- [x] **Step 4: Document accepted runtime semantics**

In `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`, update the decoder/error bullets under `Intentional Matches` to state:

```markdown
- Response decoder semantics match iOS: JSON decoders parse the body bytes without gating on response `Content-Type`; JSON decoders reject empty bodies, including empty `204` responses; endpoints expecting empty, blank, `null`, or `{}` bodies must use the empty decoder.
- Mavio backend error mapping matches iOS: retained error bodies are capped at 256 KiB; oversized backend envelopes may still expose bounded `code` and `msg` summary fields, but `detail` is intentionally dropped once the body exceeds the retention limit.
```

- [x] **Step 5: Run focused verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter DecoderErrorMappingContractFixtureTests
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*DecoderErrorMappingContractFixtureTest' --rerun-tasks
```

Expected: both commands pass.

- [x] **Step 6: Close the issue and commit**

Update `docs/superpowers/issues/2026-06-30-network-decoder-error-contract-hardening.md`:

```markdown
Status: complete
Label: ready-for-agent
```

Check all acceptance criteria and add verification notes. Commit repository changes at the relevant git boundaries without staging unrelated `docs/mindmaps/`, `docs/network-review/2026-06-30-multi-agent-strict-review.md`, or `/Users/leoqin/Developer/Mavio/mavio_android/settings.gradle.kts`.
