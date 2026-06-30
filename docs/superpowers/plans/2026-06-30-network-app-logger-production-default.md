# Network App Logger Production Default Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make app-level network client assembly default to silent network logging while preserving explicit logger injection.

**Architecture:** Leave core network packages alone because they already default to `NoopNetworkLogger`. Change only app glue dependency defaults, then verify dependency propagation through public/internal factory paths.

**Tech Stack:** Swift/XCTest for iOS app wiring tests; Kotlin/JUnit/Gradle for Android app-networking tests.

---

### Task 1: iOS App Logger Default

**Files:**
- Modify: `MavioTests/NetworkWiringTests.swift`
- Modify: `Mavio/Networking/NetworkClient.swift`

- [ ] **Step 1: Write the failing iOS test**

Change the default logger assertion in `testAppNetworkClientDependenciesUseProductionDefaults` to expect `NoopNetworkLogger`, and keep the explicit app logger propagation test expecting `AppNetworkLogger`.

- [ ] **Step 2: Run iOS focused RED**

Run:

```bash
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkClientDependenciesUseProductionDefaults
```

Expected: the test fails because the default is still `AppNetworkLogger`.

- [ ] **Step 3: Implement minimal iOS default change**

Change `MavioAPIClient.Dependencies` default `logger` argument from `AppNetworkLogger()` to `NoopNetworkLogger()`.

- [ ] **Step 4: Run iOS focused GREEN**

Run the same focused test and the explicit logger propagation tests in `NetworkWiringTests`.

### Task 2: Android App Logger Default

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/test/kotlin/com/mavio/app/networking/MavioAPIClientTest.kt`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/mavio-app-networking/src/main/kotlin/com/mavio/app/networking/MavioAPIClient.kt`

- [ ] **Step 1: Write the failing Android tests**

Add tests asserting default `Dependencies.production`, `.static`, and `.placeholderForTesting` use `NoopNetworkLogger`; keep or add a test showing explicit `AppNetworkLogger` injection is preserved.

- [ ] **Step 2: Run Android focused RED**

Run:

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.MavioAPIClientTest
```

Expected: the new default logger tests fail because defaults still use `AppNetworkLogger`.

- [ ] **Step 3: Implement minimal Android default change**

Change the default logger arguments in `Dependencies.production`, `.static`, and `.placeholderForTesting` from `AppNetworkLogger()` to `NoopNetworkLogger()`.

- [ ] **Step 4: Run Android focused GREEN**

Run the same focused Android test class and confirm it passes.

### Task 3: Close Issue and Verify

**Files:**
- Modify: `docs/superpowers/issues/2026-06-30-network-app-logger-production-default.md`

- [ ] **Step 1: Mark acceptance criteria complete**

Update the issue with focused verification notes and mark `Status: complete`.

- [ ] **Step 2: Run final status checks**

Run git status in iOS root, iOS package, Android root, and Android nested network repo. Confirm only intended files changed and pre-existing unrelated dirty files remain untouched.
