# Decoder Empty JSON Contract Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close DEC-1 with an explicit shared contract: JSON decoders reject empty successful bodies, and empty/204 endpoints must use the empty decoder.

**Architecture:** Preserve production behavior on both platforms. Extend the shared decoder/error fixture and documentation so the accepted behavior is visible and regression-tested through the real iOS and Android endpoint pipelines.

**Tech Stack:** Shared JSON contract fixtures, Swift Package Manager/XCTest, Kotlin/JUnit/Gradle.

---

### Task 1: Document And Characterize Empty JSON Decode Semantics

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/NetworkContractFixtures/decoder-error-mapping.json`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/ContractFixtureLoaderTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/docs/android-network-contract.md`

- [x] **Step 1: Extend the shared fixture**

Add `json-empty-200-maps-to-decoding-failed` next to the existing `json-empty-204-maps-to-decoding-failed` fixture. The case uses `decoder: "sampleJson"`, empty body bytes, and expects `decodingFailed`.

- [x] **Step 2: Update Android fixture smoke coverage**

Raise the `decoder-error-mapping.json` minimum case count from 8 to 9 in `ContractFixtureLoaderTest`.

- [x] **Step 3: Document the accepted decoder rule**

Update `android-network-contract.md` to state that JSON decoders reject empty successful bodies, including empty `200` and `204` responses, and that endpoints expecting empty, blank, `null`, or `{}` bodies must use the empty decoder.

- [x] **Step 4: Run focused verification**

Run:

```bash
swift test --package-path Packages/MavioNetwork --filter DecoderErrorMappingContractFixtureTests
cd /Users/leoqin/Developer/Mavio/mavio_android
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests '*DecoderErrorMappingContractFixtureTest' --tests '*ContractFixtureLoaderTest'
```

Expected: PASS.

Observed: PASS.
