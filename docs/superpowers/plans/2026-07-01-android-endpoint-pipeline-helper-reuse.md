# Android Endpoint Pipeline Helper Reuse Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reuse stateless helper instances inside Android `EndpointPipeline` and guard against reintroducing repeated helper allocations.

**Architecture:** Keep the same pipeline control flow and public APIs. Convert computed/repeated helper construction into stable private fields and add a source-shape regression test scoped to `EndpointPipeline.kt`.

**Tech Stack:** Kotlin, JUnit, Gradle.

---

### Task 1: Reuse EndpointPipeline Helpers

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/EndpointPipeline.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/NetworkPipelineTest.kt`

- [x] **Step 1: Write failing source guard**

Add a test that reads `EndpointPipeline.kt` and asserts:

- `eventRecorder` is not declared with a custom `get()`.
- `requestPreparer` is not declared with a custom `get()`.
- `EndpointPipeline.kt` contains exactly one `TransportRetryPolicy()` construction.
- `EndpointPipeline.kt` contains exactly one `EndpointFailureClassifier()` construction.

- [x] **Step 2: Run focused test to verify RED**

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.endpoint pipeline reuses stateless helpers'
```

Expected: fails because the current pipeline uses computed properties and repeated constructor calls.

- [x] **Step 3: Refactor EndpointPipeline helpers**

Replace computed properties and repeated constructor calls with stable private fields:

```kotlin
private val eventRecorder = NetworkEventRecorder(logger)
private val requestPreparer = EndpointRequestPreparer(environment, deviceInfo)
private val transportRetryPolicy = TransportRetryPolicy()
private val failureClassifier = EndpointFailureClassifier()
```

Use those fields at all call sites.

- [x] **Step 4: Run focused test to verify GREEN**

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.endpoint pipeline reuses stateless helpers'
```

- [x] **Step 5: Run Android network regression**

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

- [x] **Step 6: Close issue and commit**

Record RED/GREEN verification and commit only the scoped Android files plus iOS-root tracking files.
