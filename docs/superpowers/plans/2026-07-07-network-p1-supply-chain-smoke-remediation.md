# Network P1 Supply Chain and Smoke Remediation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the four local P1 gaps from the latest review without expanding public API or touching deferred URL input-defense work.

**Architecture:** Each slice adds a fail-first regression check, then the smallest implementation change. Runtime security defaults live in `Tools/MavioBackendSmoke`; CI hardening lives in existing validators.

**Tech Stack:** Swift/XCTest, Ruby YAML validators, Bash validators, GitHub Actions YAML.

---

### Task 1: BackendSmoke Cleartext Opt-In

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Sources/MavioBackendSmoke/main.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Tools/MavioBackendSmoke/Tests/MavioBackendSmokeTests/DisposableAccountTests.swift`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

Steps:
- [ ] Add tests that default base URL is HTTPS, explicit HTTP fails without `MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1`, and explicit HTTP passes with opt-in.
- [ ] Run the backend smoke tests and verify the default HTTPS/cleartext rejection tests fail before implementation.
- [ ] Change BackendSmoke base URL default to HTTPS and add cleartext opt-in validation after URL parsing.
- [ ] Update CI config validator string checks to reject HTTP default in BackendSmoke.
- [ ] Run `swift test --package-path Tools/MavioBackendSmoke` and `ruby Scripts/validate-network-ci-config.rb`.

### Task 2: Gradle Strict Command Parsing

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

Steps:
- [ ] Add Android validator fixture where `./gradlew :mavio-network:check :mavio-app-networking:check` is followed by `echo --dependency-verification strict`; assert failure.
- [ ] Add iOS validator logic that extracts shell continuation blocks and checks strict args on the actual `./gradlew` block only.
- [ ] Run validator tests and confirm the new Android fixture fails before implementation.
- [ ] Implement command-block parsing for Android validator and update iOS validator helper.
- [ ] Run Android dependency verification validator tests and iOS CI config validator.

### Task 3: Immutable Action Ref Validation

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`

Steps:
- [ ] Add validators that scan all workflow `uses:` values.
- [ ] Require each local action ref to match `@` plus a full 40-character hex SHA.
- [ ] Verify current workflows pass.
- [ ] Use a temporary mutated workflow probe to confirm mutable refs fail.

### Task 4: Dependency Artifact Drift Gate

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`

Steps:
- [ ] Extend git drift checking to include modified and untracked files.
- [ ] Cover root and `mavio-network` lockfiles, verification metadata, wrapper properties, and NetworkContractFixtures checksum manifests.
- [ ] Use temporary modified-file probes to confirm the validator fails.
- [ ] Run the Android CI config validator.

### Task 5: Review and Commit

Steps:
- [ ] Dispatch focused reviewers for BackendSmoke security, Gradle/action validator robustness, and artifact drift gate.
- [ ] Fix any reviewer-blocking issues.
- [ ] Commit iOS and Android root changes separately.
