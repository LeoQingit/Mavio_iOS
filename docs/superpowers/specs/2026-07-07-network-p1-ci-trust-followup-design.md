# Network P1 CI Trust Follow-up Design

## Goal

Close the latest P1 review findings where CI or local gates can report success while validating a different or weaker artifact than the production gate will run.

## Scope

This pass fixes gate truthfulness only:

- Android Gradle dependency verification workflow validation.
- Android wrapper drift after early wrapper validation.
- iOS coverage threshold and critical-pattern downgrades through workflow environment.
- iOS cross-repo Android source checks reading dirty sibling state instead of the pinned CI ref.
- iOS package submodule gitlink drift between local validation and clean CI checkout.

This pass does not change URL, host, path, or baseURL input-defense behavior. It also does not implement production logout UX for `UserCore.shared.setLoginVC()`; that remains a separate app-level HITL issue because the correct target state is a product/session architecture decision.

## Decisions

### Android persistent environment poisoning

The Android workflow validator must treat any non-Gradle run step as untrusted unless it can prove the step cannot mutate GitHub's persistent shell environment. The validator will reject shell constructs that can synthesize `GITHUB_ENV`, `GITHUB_PATH`, or `BASH_ENV` without literal tokens, including ANSI-C strings, string concatenation patterns, and indirect environment expansion. This keeps the existing minimal workflow model: one direct allowlisted Gradle command and no persistent environment mutation across steps.

### Android wrapper drift

The Android network CI config validator must include the root wrapper executable files and wrapper jar in its final drift check. If any build logic mutates the wrapper after the early wrapper validator has passed, the network gate must fail before the final Gradle invocation can rely on the mutated wrapper.

### Android metadata markers

Required Gradle dependency components must be checked with XML semantics, not grep. Component markers in XML comments must not satisfy required component presence. This is P2 from the review, but it is cheap and belongs in the same validator hardening slice.

### iOS coverage thresholds

Coverage thresholds and critical coverage patterns are policy, not runtime tuning. CI must run `Scripts/run-network-coverage.sh` with the checked-in defaults. The validator must reject workflow-level, job-level, or step-level overrides for:

- `MAVIO_IOS_PACKAGE_COVERAGE_MIN_PERCENT`
- `MAVIO_IOS_APP_COVERAGE_TARGET_NAME`
- `MAVIO_IOS_APP_COVERAGE_MIN_PERCENT`
- `MAVIO_IOS_APP_CRITICAL_COVERAGE_MIN_PERCENT`
- `MAVIO_IOS_APP_CRITICAL_COVERAGE_PATTERNS`

Local developers may still override these env vars when running the script manually.

### iOS Android pinned-ref validation

When the iOS validator inspects Android source, it must first ensure the local Android checkout is exactly at `.github/network-ci/android-ref.txt` and clean for the network-relevant paths. A dirty or different sibling checkout must fail instead of letting local state stand in for CI state.

### iOS package gitlink drift

The iOS root validator must detect when `Packages/MavioNetwork` is checked out at a clean but uncommitted gitlink. The submodule's internal cleanliness is not sufficient; the superproject gitlink must also match the committed index.

## Test Strategy

Each fix is driven by a failing negative test or probe before production code changes:

- Android validator tests create malicious workflow/metadata fixtures and assert failure.
- Android network CI validation is checked with a wrapper pathspec drift assertion.
- iOS validator probes mutate workflow env and git state in temp copies where possible.
- Existing validator test suites remain green.

## Acceptance Criteria

- Persistent shell env mutation via synthesized `GITHUB_ENV`/`BASH_ENV` is rejected.
- Required dependency metadata markers inside XML comments are rejected.
- Android wrapper root scripts and jar are included in drift protection.
- iOS CI workflows cannot lower coverage thresholds or narrow critical coverage patterns through env.
- iOS validator rejects Android sibling checkout drift or dirty network files when Android source checks are required.
- iOS validator rejects `Packages/MavioNetwork` gitlink drift even when the submodule worktree is internally clean.
