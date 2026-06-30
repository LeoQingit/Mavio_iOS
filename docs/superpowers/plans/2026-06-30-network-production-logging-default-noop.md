# Network Production Logging Default Noop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make production network logging opt-in by ensuring Android `AppNetworkLogger()` is no-op by default while explicit sinks still work.

**Architecture:** Keep the core network logging model unchanged. Modify only Android app glue logger defaults and tests; iOS already defaults to `NoopNetworkLogger` and has existing coverage.

**Tech Stack:** Kotlin/JVM tests with Gradle, Swift XCTest existing coverage, local markdown issue tracker.

---

## File Structure

- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkLogger.kt`: change the default sink from `System.err.println` to no-op.
- Modify `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`: add source audit for no default stderr sink and keep explicit sink behavior.
- No iOS source changes planned; existing `/Users/leoqin/Developer/Mavio/mavio_ios/MavioTests/NetworkWiringTests.swift` covers default Noop and explicit logger preservation.

### Task 1: Android App Logger Default

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/AppNetworkLogger.kt`

- [ ] **Step 1: Write the failing source-shape test**

Add this test near the existing app network logger tests:

```kotlin
@Test
fun `app network logger default does not write to stderr`() {
    val source = appNetworkLoggerSource()

    assertFalse(source.contains("System.err.println"))
}
```

- [ ] **Step 2: Run the focused Android test and verify RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.app network logger default does not write to stderr'
```

Expected: FAIL because `AppNetworkLogger.kt` currently contains `System.err.println`.

- [ ] **Step 3: Implement the no-op default sink**

Change:

```kotlin
internal class AppNetworkLogger(
    private val sink: (String) -> Unit = { System.err.println(it) }
) : NetworkLogger {
```

to:

```kotlin
internal class AppNetworkLogger(
    private val sink: (String) -> Unit = {}
) : NetworkLogger {
```

- [ ] **Step 4: Run focused Android logger tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.app network logger*' --tests 'com.mavio.app.networking.MavioAPIClientTest.app dependencies default to noop network logger'
```

Expected: PASS. This proves the default is no-op, explicit sinks still emit, and dependency factories still default to `NoopNetworkLogger`.

- [ ] **Step 5: Run Android app-networking tests**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test
```

Expected: PASS.

- [ ] **Step 6: Run iOS existing logging wiring tests**

Run:

```bash
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testAPIClientDependenciesUseAppDefaults -only-testing:MavioTests/NetworkWiringTests/testAPIClientDependenciesPreserveExplicitAppNetworkLogger
```

Expected: PASS if the simulator runtime is available. If unavailable locally, record the environment failure and rely on unchanged iOS source plus existing tests.

- [ ] **Step 7: Commit Android and docs**

```bash
git -C /Users/leoqin/Developer/Mavio/mavio_android add mavio-app-networking
git -C /Users/leoqin/Developer/Mavio/mavio_android commit -m "fix: keep app network logging opt-in"
git -C /Users/leoqin/Developer/Mavio/mavio_ios add docs/superpowers/issues/2026-06-30-network-production-logging-default-noop.md docs/superpowers/specs/2026-06-30-network-production-logging-default-noop-design.md docs/superpowers/plans/2026-06-30-network-production-logging-default-noop.md
git -C /Users/leoqin/Developer/Mavio/mavio_ios commit -m "docs: plan production logging defaults"
```

## Self-Review

- Spec coverage: Android default no-op, explicit sink behavior, dependency default Noop, iOS default Noop coverage, and no URL/input defense changes are covered.
- Placeholder scan: no placeholders remain.
- Type consistency: `AppNetworkLogger`, `NoopNetworkLogger`, and `MavioAPIClientTest` names match current source.
