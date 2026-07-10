# Network P1 CI Trust Follow-up Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the network CI validators fail closed when workflow, wrapper, coverage, pinned-ref, or submodule state can otherwise produce false-green validation.

**Architecture:** Keep the existing script-based gate design. Add targeted negative probes to the validator test suites, then harden the validators with semantic checks and explicit drift pathspecs. Do not add public runtime API or change URL/host/path/baseURL behavior.

**Tech Stack:** Bash, Ruby, YAML parsing, REXML, Git pathspec status checks, local markdown issue tracker.

---

### Task 1: Android Gradle Dependency Verification Validator

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`

- [ ] **Step 1: Write failing tests**

Add tests that:

- Create a workflow step using `k=GITHUB$'_ENV'` and `BASH$'_ENV'` to write persistent shell state, then assert the validator fails.
- Create metadata where required component strings appear only inside XML comments, then assert the validator fails.

- [ ] **Step 2: Run tests to verify red**

Run:

```bash
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh
```

Expected: FAIL on the new env-poisoning and XML-comment probes.

- [ ] **Step 3: Implement minimal hardening**

Update `validate-gradle-dependency-verification.sh` to:

- Reject persistent environment mutation through literal tokens and common synthesis forms.
- Parse metadata required components with REXML and match actual `<component>` elements by `group`, `name`, and `version`.

- [ ] **Step 4: Verify green**

Run:

```bash
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh
```

Expected: PASS.

### Task 2: Android Wrapper Drift Protection

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`

- [ ] **Step 1: Write or identify failing drift probe**

Confirm the final `assert_no_git_drift` pathspec omits:

```text
gradlew
gradlew.bat
gradle/wrapper/gradle-wrapper.jar
```

- [ ] **Step 2: Implement minimal pathspec fix**

Add those three wrapper paths to the Android root drift check.

- [ ] **Step 3: Verify**

Run:

```bash
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh
```

Expected: PASS on clean relevant wrapper state, or FAIL only for legitimate existing dirty network files.

### Task 3: iOS Coverage Workflow Policy

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`
- Inspect: `/Users/leoqin/Developer/Mavio/mavio_ios/.github/workflows/network-unit.yml`

- [ ] **Step 1: Write failing validator probes**

Add probes that inject forbidden coverage env keys at workflow/job/step scope and assert `validate-network-ci-config.rb` rejects them.

- [ ] **Step 2: Run red**

Run:

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
```

Expected: FAIL for the injected probe before hardening.

- [ ] **Step 3: Implement policy validator**

Reject CI env overrides for the five iOS coverage policy keys:

```text
MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT
MAVIO_IOS_APP_COVERAGE_TARGET_NAME
MAVIO_IOS_APP_COVERAGE_MIN_PERCENT
MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT
MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS
```

- [ ] **Step 4: Verify green**

Run:

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
```

Expected: PASS unless the current working tree has intentionally dirty files that the validator is now meant to reject.

### Task 4: iOS Android Pin and Submodule Drift

**Files:**
- Modify: `/Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb`

- [ ] **Step 1: Write failing probes**

Add behavior probes for:

- Android sibling `HEAD` not matching `.github/network-ci/android-ref.txt`.
- Android sibling dirty network path.
- iOS root gitlink drift for `Packages/MavioNetwork` with clean submodule internals.

- [ ] **Step 2: Run red**

Run:

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
```

Expected: FAIL for the newly injected probes before implementation.

- [ ] **Step 3: Implement minimal git-state checks**

Add validator checks that:

- Compare Android sibling `HEAD` to the pinned ref before Android source assertions.
- Reject dirty Android network-relevant paths when Android repo is available.
- Reject root-level `Packages/MavioNetwork` gitlink status.

- [ ] **Step 4: Verify green**

Run:

```bash
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
```

Expected: PASS only when the checked local state matches the pinned/committed state.

### Task 5: Review and Final Verification

**Files:**
- Review all files touched by Tasks 1-4.

- [ ] **Step 1: Run focused validators**

Run:

```bash
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh
bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh
ruby /Users/leoqin/Developer/Mavio/mavio_ios/Scripts/validate-network-ci-config.rb
git -C /Users/leoqin/Developer/Mavio/mavio_ios diff --check
git -C /Users/leoqin/Developer/Mavio/mavio_android diff --check
```

- [ ] **Step 2: Request subagent review**

Dispatch one reviewer for Android CI hardening and one reviewer for iOS CI hardening. Ask them to find bypasses and false-green paths, not style issues.

- [ ] **Step 3: Record remaining HITL**

Keep production auth invalidation as a separate HITL issue. Do not implement a fake logout side effect in this CI-hardening pass.
