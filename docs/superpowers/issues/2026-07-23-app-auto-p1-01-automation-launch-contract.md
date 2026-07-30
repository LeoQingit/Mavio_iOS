# Add the DEBUG-only automation launch contract

Status: complete
Labels: test-automation, ios, xcuittest, security
Priority: P1
Phase: P1
Parent: `docs/app-automation-test-plan.md`
Depends on: None (P0 practical checkpoint accepted; clean-checkout/remote checks are deferred)

## Goal

Extend the existing `MavioInteractionUITests` infrastructure with a deterministic,
versioned, DEBUG-only App launch contract.

## Scope

- Parse `--automation-mode`, `--automation-scenario`, and `--automation-reset-data`
  centrally; add account/media/network options only when a consuming slice needs them.
- Reject unknown, missing, or conflicting automation/debug fixture arguments.
- Reset persistent auth before session bootstrap, without mutating View private state.
- Preserve production composition and make automation injection unreachable in Release.

## TDD slices

1. Parser rejects incomplete/unknown/conflicting input.
2. `logged-out` reset is idempotent and completes before bootstrap.
3. Release behavior cannot select an automation scenario.

## Verification

Run focused parser/composition tests, a Debug simulator build, and a Release build.

## Acceptance criteria

- Existing interaction fixtures/tests continue to pass.
- Keychain/local state is reset deterministically; uninstall is not the mechanism.
- Failure is observable and fail closed.
- No credential, token, password, or verification code is logged.

## Review focus

Review startup ordering, Release attack surface, fixture conflicts, and test seams.

## Implementation record

Implemented on 2026-07-23:

- added one centralized `#if DEBUG` contract for the exact
  `--automation-mode --automation-scenario logged-out --automation-reset-data`
  launch;
- rejected incomplete, unknown, duplicate, unsupported-scenario, and existing
  debug-fixture conflicts before any reset;
- synchronously deleted the Keychain credential and cleared both file and
  Keychain restore-suppression state before `ContentView` can be constructed;
- made repeated logged-out resets safe and converted parse/reset errors into the
  non-sensitive `mavio.automation.launch-failed` fail-closed view;
- kept the parser, reset path, failure view, and App integration unreachable from
  Release compilation.

TDD evidence:

- first RED: the focused test build failed because
  `AutomationLaunchConfiguration` did not exist;
- subsequent RED slices reproduced ordinary-launch misclassification, missing
  reset behavior, and debug-fixture conflict acceptance;
- GREEN: 8 automation contract tests and the existing recording-guide launch
  fixture regression pass on simulator;
- Debug simulator build: pass;
- Release simulator build: pass, with no automation contract flags or failure
  identifier present in the built executable.

Files:

- `Mavio/App/MavioApp.swift`
- `Mavio/Debug/AutomationLaunchConfiguration.swift`
- `MavioTests/AutomationLaunchConfigurationTests.swift`

## Independent review

- Spec review: **PASS**, with no P0-P3 findings.
- Standards review: **PASS**, with no P0-P3 findings.
- Independent validation confirmed the 8 focused automation-contract tests and
  existing recording-guide fixture regression pass, both Debug and Release
  simulator builds succeed, and the Release executable contains no automation
  launch flags or failure-view identifier.
