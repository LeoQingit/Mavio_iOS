# Network High/P1 Gate and Runtime Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the network CI gates prove the intended checks and tests truly ran, and fix iOS proactive auth refresh failure reporting.

**Architecture:** Keep the current shell/Ruby validator model but make protected commands exact and fail-closed. Use JUnit XML and XCTest result artifacts for execution proof. Keep runtime changes narrowly scoped to auth refresh failure reporting.

**Tech Stack:** Bash, Ruby, REXML, YAML, xcodebuild/xccov/xcresulttool, Gradle/JUnit XML, Swift, Kotlin, Homebrew OpenJDK 17.

---

### Task 1: Android CI Supply-Chain Gate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`

- [ ] Add failing tests/fixtures for attacker action repository, tab-separated unapproved Gradle invocation, and metadata `trusted-artifacts`.
- [ ] Implement exact trusted action allowlist.
- [ ] Detect `./gradlew` followed by any shell whitespace.
- [ ] Reject metadata `trusted-artifacts` and `trust` elements.
- [ ] Run Android validator tests and actual validators.

### Task 2: iOS CI Validator Self-Bypass

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Inspect: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`
- Inspect: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-real-backend.yml`

- [ ] Add failing behavior probes for no-op `ci-config` validator step, conditional Android checkout, language-level persistent env mutation, and failure-masked Gradle command.
- [ ] Require exact validator command in required jobs.
- [ ] Reject conditional Android checkout in required CI jobs.
- [ ] Reject protected workflow run steps that can mutate persistent env before gates.
- [ ] Reject `|| true`, `&& true`, and `; true` around protected Gradle invocations.
- [ ] Run Ruby syntax check and validator.

### Task 3: Test Execution Truthfulness

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-network-unit-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-real-backend-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/run-cross-platform-network-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify as needed: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`

- [ ] Add structured parser probes for skipped XCTest and forged real-backend log strings.
- [ ] Add JUnit parser probe for matching testcase with `failure` or `error`.
- [ ] Add Android unit post-test JUnit execution gate for both modules.
- [ ] Validate structured execution evidence in scripts.
- [ ] Run focused parser/validator commands.

### Task 4: iOS Proactive Auth Refresh Reporting

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Sources/MavioNetwork/Core/AuthRetryHandler.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift` or nearest auth retry tests

- [ ] Add failing test where proactive `.refreshable` access hits `AuthSessionReuseRefreshFailure` with nil/empty token and non-`NetworkError` refresh failure.
- [ ] Assert refresh failure reporter is called before the request fails.
- [ ] Implement minimal reporting parity with explicit refresh.
- [ ] Run focused Swift package tests.

### Task 5: Review and Verification

**Files:**
- All files touched above.

- [ ] Run `java -version` and Gradle targeted tests using JDK 17.
- [ ] Run Android validator tests and actual validators.
- [ ] Run Ruby syntax and iOS validator checks, noting expected dirty-tree fail-closed if present.
- [ ] Run `git diff --check` for iOS, iOS package, Android, Android package.
- [ ] Dispatch subagent review for CI gate hardening and iOS auth refresh runtime.
