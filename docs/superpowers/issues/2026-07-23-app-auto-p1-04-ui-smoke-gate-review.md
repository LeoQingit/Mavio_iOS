# Add and independently review the App UI smoke gate

Status: complete
Labels: test-automation, ios, xcuittest, ci, review
Priority: P1
Phase: P1
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p1-03-login-home-profile-smoke.md`, `docs/superpowers/issues/2026-07-23-app-auto-p1-03a-registration-reset-smoke.md`

## Goal

Make the focused local UI smoke suite reproducible in PR CI and independently prove
that it cannot pass without executing its planned black-box tests.

## Scope

- Add a canonical UI smoke runner using the existing UI target and focused suites.
- Emit structured xcresult, logs, screenshots/hierarchy, and failure classification.
- Add a thin PR workflow with no public-network or live-backend dependency.
- Run twice from clean simulator state, poison missing/zero/failed evidence, and perform
  an independent spec/test-trust/security review.

## TDD slices

1. Structured guard rejects missing/zero/incomplete UI results.
2. Local smoke runner passes and preserves evidence.
3. Static CI check fails until the workflow invokes only the runner.
4. Independent reviewer runs and poisons the complete gate.

## Verification

Run the runner twice, the structured poison probes, workflow checks, and Release
automation-surface inspection.

## Acceptance criteria

- The smoke target is 15 minutes or less on the reference simulator.
- Retries are disabled and first-failure evidence is retained.
- Missing tests, crash, boot failure, or parser failure cannot turn green.
- No unresolved P0-P3 review finding remains; P2 start decision is recorded.

## Review focus

Review deterministic cold start, Release isolation, flaky risks, CI evidence, and scope.

## Slice 1 — structured evidence verifier

Added:

- `Scripts/verify-app-ui-smoke-evidence.rb`
- `Scripts/verify-app-ui-smoke-evidence-tests.rb`

The verifier accepts only `--discovery`, `--results`, and `--output`. It consumes
Xcode structured discovery JSON plus `xcresulttool get test-results tests` JSON,
requires the `MavioInteractionUITests` target and these three black-box tests:

- `LoggedOutLaunchTests/testLoggedOutLaunchRemainsStableAfterRelaunch()`
- `AuthenticationSmokeTests/testFixedLocalAccountLogsInAndReachesHome()`
- `RegistrationResetSmokeTests/testRegistersLogsOutResetsPasswordAndLogsIn()`

It rejects missing, empty, or malformed inputs; zero or disabled discovery;
duplicate or wrong-target identifiers; missing critical tests; discovery/result
set disagreement; and any failed, skipped, or unknown result. `summary.json` is
written only after all checks pass.

TDD evidence:

- RED: before the verifier existed,
  `ruby Scripts/verify-app-ui-smoke-evidence-tests.rb` ran 16 probes and reported
  16 expected failures.
- GREEN: the completed suite runs 19 probes / 71 assertions with 0 failures,
  0 errors, and 0 skips.
- `ruby -c` passes for both Ruby files.
- `git diff --check` passes for both Ruby files.

The first independent spec review found one P2: positional arguments were not
rejected after the three named options. A focused RED probe reproduced the
false PASS (1 run / 1 failure); the verifier now rejects remaining arguments,
and the focused GREEN probe passes (1 run / 3 assertions). Independent spec
re-review passes with no remaining P0–P3 finding in Slice 1.

Slice 1 is ready for the next slice. Runner and workflow work remain in Slices
2 and 3.

## Slice 2 — canonical local UI smoke runner

Added:

- `Scripts/run-app-ui-smoke.sh`
- `Scripts/run-app-ui-smoke-tests.rb`

The runner accepts one `--output-dir` that must not already exist. It creates
and later deletes its own temporary iPhone Simulator, clears real-backend
environment variables from the host test process and Simulator launch
environment, dynamically enumerates and serially executes the complete
`MavioInteractionUITests` target, and retains:

- Xcode and Simulator environment evidence
- discovery JSON and log
- signed `xcodebuild` log and `.xcresult`
- structured test-results JSON and verifier summary
- exported attachments and manifest
- runner log, classification, and gate summary

The test phase has one 720-second deadline and uses a process group with
TERM, a five-second grace, and KILL. XCTest retry flags and repetition flags
are absent, so Xcode performs its default single execution; Xcode 26 rejects
the literal `-test-iterations 1` option.

TDD evidence:

- Initial RED: 7 probes / 7 failures before the runner existed.
- First GREEN: 7 probes / 82 assertions, 0 failures.
- Real CLI RED: Xcode 26 rejected `-test-iterations 1` with status 64 before
  discovery. A focused probe reproduced the invalid option; removing it
  produced 1 run / 41 assertions GREEN.
- Real structured discovery then produced 11 enabled
  `MavioInteractionUITests` identifiers and an empty top-level `errors` array.
  That run was intentionally terminated before test completion during review;
  the runner deleted its temporary Simulator and retained a FAIL gate summary.

Independent review found and closed three P2 issues:

1. A non-empty discovery `errors` array could false-green. A focused poison
   probe was RED (1 run / 1 failure); the verifier now accepts only a missing
   or empty array and the focused probe is GREEN (1 run / 3 assertions).
2. The timeout process-group contract lacked a behavioral probe. The new
   six-second deadline / one-second grace probe runs a TERM-ignoring fake
   leader and child, verifies both are gone after KILL, checks nonzero
   `test-execution-failed` classification, and confirms temporary Simulator
   deletion (1 run / 11 assertions).
3. The success probe used a substring assertion that could accept a
   class-specific `-only-testing` allowlist and did not reject
   `-skip-testing`. The probe now tokenizes both discovery and execution
   commands, requires the exact full-target token, and requires zero skip
   tokens. A class-specific mutation failed at the exact-token assertion, a
   skip mutation failed at the zero-skip assertion, and the unmodified runner
   passes the focused probe (1 run / 43 assertions).

Final local regression:

- Evidence verifier: 20 runs / 74 assertions, 0 failures, errors, or skips.
- Runner probes: 8 runs / 95 assertions, 0 failures, errors, or skips.

Slice 2 is ready for independent re-review and one accepted real Simulator
GREEN run. Workflow work remains out of scope until that review completes.

## Slice 3 — thin PR workflow

Added:

- `Scripts/validate-app-ui-smoke-workflow.rb`
- `Scripts/validate-app-ui-smoke-workflow-tests.rb`
- `.github/workflows/app-ui-smoke.yml`

The YAML-aware validator requires one `pull_request` trigger, one
`app-ui-smoke` macOS job with `timeout-minutes: 15`, and exactly four steps:

1. pinned checkout with recursive submodules and no persisted credentials;
2. `ruby Scripts/validate-app-automation-plan.rb`;
3. `Scripts/run-app-ui-smoke.sh --output-dir artifacts/app-ui-smoke`;
4. pinned `always()` artifact upload of `artifacts/app-ui-smoke` with
   `if-no-files-found: error`.

It rejects missing or duplicated canonical commands/actions, extra run
commands or jobs, wrong timeout/artifact policy, direct `xcodebuild` or
`simctl`, backend environment or secrets, retries, and failure masking. The
workflow delegates all UI execution and Simulator ownership to the canonical
runner.

TDD evidence:

- RED: before the validator and workflow existed, 11 probes / 11 failures.
- GREEN: 11 probes / 48 assertions, 0 failures, errors, or skips.
- The validator passes against the actual repository workflow.
- Ruby syntax, YAML parsing, and scoped diff checks pass.

Independent review found one P2 false-green: the job, checkout, policy, or
runner step could declare `if: false` and be skipped. Two focused probes were
RED (2 runs / 2 failures). The validator now forbids job-level `if` and any
`if` on the three non-upload steps while retaining the upload's exact
`always()` requirement. Focused GREEN is 2 runs / 12 assertions; the final
workflow suite is 13 runs / 60 assertions with 0 failures, errors, or skips.

Slice 3 is ready for independent review. No UI runner was executed in this
slice.

## Slice 4 — accepted real-run checkpoint

Two consecutive canonical runner executions are accepted:

- `/tmp/mavio-app-ui-smoke-real-1-20260723-2212`
- `/tmp/mavio-app-ui-smoke-real-2-20260723-2216`

Each run records:

- `discovered = executed = passed = 11`
- `skipped = failed = unknown = 0`
- the three required authentication smoke identifiers
- a present signed `.xcresult`
- discovery JSON, test-results JSON, verifier summary, gate summary, logs,
  attachment export, and attachment manifest
- an independent verifier recheck PASS

The runner-created Simulators
`EDE6A6A1-7590-4297-9911-B0186590E787` and
`14F508AB-ED1A-46DE-BAD1-EAB8D04BFE29` are both absent after their runs,
confirming cleanup.

Final automated policy suites:

- Runner: 9 runs / 105 assertions, 0 failures, errors, or skips.
- Evidence verifier: 20 runs / 74 assertions, 0 failures, errors, or skips.
- Workflow validator: 13 runs / 60 assertions, 0 failures, errors, or skips.

P1-04 is ready for final independent review.

### Final Standards remediation

Final review reproduced a clean-checkout CI blocker: the workflow passes
`artifacts/app-ui-smoke`, but the runner's single-level `mkdir` failed when
the `artifacts` parent did not exist, before any evidence could be created.

- RED: the nested-output probe failed with
  `mkdir: artifacts: No such file or directory` (1 run / 2 assertions).
- GREEN: after confirming the complete output path does not exist, the runner
  creates missing parents and then creates the unique output directory
  (1 run / 10 assertions).
- The existing-output probe remains GREEN and still rejects before any tool
  invocation (1 run / 4 assertions).
- Final regression: runner 9/105, verifier 20/74, workflow validator 13/60,
  all with 0 failures, errors, or skips; the live workflow validator passes.

The parent checkpoint refreshed the current structured inventory to
`MavioTests=1364`, `MavioInteractionUITests=11`, and Packages `673/29/27`,
with `canonicalDeterministicCount=2093` and fingerprint
`dba35cf854c87e15fd54047cc0c400c69d7a398641f71cf6a0feb07c542452e1`.
The plan validator, its probes, the live UI workflow validator, JSON parsing,
and scoped diff check all pass. The accepted historical P0 checkpoint remains
separately recorded as 2,069 tests, 5 skips, 0 failures, and 61.72% coverage.

Final independent Spec Review: PASS, no remaining P0-P3 finding.

Final independent Standards/test-trust Review: PASS, no remaining P0-P3
finding. P1-04 is complete; physical-device validation is the next phase.

## Post-completion physical-device checkpoint

On 2026-07-24, the cleaned P1 build ran the three required black-box journeys on
Leo's iPhone 15 Pro Max / iOS 26.5.2:

- `AuthenticationSmokeTests.testFixedLocalAccountLogsInAndReachesHome`
- `LoggedOutLaunchTests.testLoggedOutLaunchRemainsStableAfterRelaunch`
- `RegistrationResetSmokeTests.testRegistersLogsOutResetsPasswordAndLogsIn`

The structured result was `executed=passed=3`, `skipped=failed=0`; registration and
password reset used the authorized DEBUG-only verification code `037941`.

The first complete 11-test device run recorded 7 passed / 4 failed: the three
committed system-edge swipe tests failed, and the registration/reset journey failed
once at its keyboard-input check after a system-notification interruption. The
second complete run recorded 8 passed / 3 failed: registration/reset passed and only
the same three swipe tests failed. The later clean three-journey checkpoint passed
3/3, so the first registration failure remains an explicit device-UI stability signal
to monitor; it is not attributed to the edge-gesture limitation or silently discarded.

For the three repeatable swipe failures, targeted probes verified correct touch
injection, correct navigation depth, and ownership of the native pop recognizer
delegate, but the physical-device XCTest event never invoked
`gestureRecognizerShouldBegin`. A manual left-edge swipe in the identical Level 3
fixture returned to Level 2. This is recorded as a physical-device XCTest automation
boundary, not an App failure: the Simulator gate retains all eight gesture tests,
while physical P1 smoke runs the three core journeys. No diagnostic probe remains in
the source.
