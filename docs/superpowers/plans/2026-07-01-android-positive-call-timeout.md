# Android Positive Call Timeout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Make Android network session timeouts finite, strictly positive, and OkHttp-bounded so callers cannot disable whole-call bounds with `Duration.ZERO`.

**Architecture:** Put validation in `NetworkSessionConfiguration` so invalid values fail at configuration creation. Keep OkHttp transport conversion focused on converting already-valid durations into millisecond values. This intentionally breaks the old explicit no-timeout opt-out.

**Tech Stack:** Kotlin, OkHttp, JUnit, Gradle.

## Execution Status

Complete as of 2026-07-01. See `docs/superpowers/issues/2026-07-01-android-positive-call-timeout.md` for RED/GREEN evidence and completion notes.

---

### Task 1: Enforce Positive Android Session Timeouts

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/core/NetworkSessionConfiguration.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/main/kotlin/com/mavio/network/session/OkHttpNetworkTransport.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin/com/mavio/network/OkHttpTransportTest.kt`

- [x] **Step 1: Write failing validation tests**

Add tests proving `NetworkSessionConfiguration(callTimeout = Duration.ZERO)`, negative durations, infinite durations, and durations above `Int.MAX_VALUE` milliseconds throw `IllegalArgumentException`.

- [x] **Step 2: Run focused tests to verify RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.default session configuration bounds whole calls like iOS resource timeout'
```

Expected: fails because zero call timeout is currently accepted.

- [x] **Step 3: Add minimal validation**

Add an `init` block to `NetworkSessionConfiguration` requiring each timeout to be finite, greater than `Duration.ZERO`, and no larger than `Int.MAX_VALUE` milliseconds.

- [x] **Step 4: Simplify timeout conversion**

Remove the zero-preserving branch in `Duration.toTimeoutMillis(...)`; retain the sub-millisecond positive clamp to `1L`.

- [x] **Step 5: Run focused tests to verify GREEN**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.default session configuration bounds whole calls like iOS resource timeout' --tests 'com.mavio.network.OkHttpTransportTest.default owned transport applies default finite whole call timeout to OkHttp client' --tests 'com.mavio.network.OkHttpTransportTest.configured call timeout bounds owned client requests' --tests 'com.mavio.network.OkHttpTransportTest.upload timeout profile overrides call timeout for upload calls' --tests 'com.mavio.network.OkHttpTransportTest.large file upload timeout profile overrides call timeout for file uploads'
```

- [x] **Step 6: Run regression tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test
```

- [x] **Step 7: Close issue and commit**

Update the issue status/checklist with RED/GREEN verification and commit only the scoped Android files plus the iOS-root issue/spec/plan tracking files.
