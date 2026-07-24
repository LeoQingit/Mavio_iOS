# P0-03e Inventory Fingerprint Preflight Gate

Status: complete
Labels: test-automation, ios, ci
Priority: P0
Phase: P0
Parent: `docs/superpowers/issues/2026-07-23-app-auto-p0-03-coverage-and-ci.md`

## Problem

The structured App test inventory is fail-closed when its validator is run
directly, but the canonical unit runner does not invoke that validator. A test
source, scheme, test plan, workflow, or workflow-reachable runner can therefore
change while the canonical gate continues to execute against stale inventory
counts.

## Goal

Make inventory consistency a mandatory preflight of the canonical unit runner, so
both unit and coverage entry points stop before simulator discovery or any test
tool when the structured inventory is missing, invalid, or stale.

## Confirmed test seam

`Scripts/run-app-unit-tests.sh` is the public canonical unit-gate boundary. Its
preflight exit status and retained preflight log are the observable contract.
`Scripts/run-app-coverage.sh` inherits this contract by invoking that runner.

## TDD slices

1. Missing validator or inventory evidence fails before `xcrun`, `xcodebuild`, or
   `swift` is invoked and retains a diagnostic log.
2. Adding or removing App and Package test inputs makes a stale source fingerprint
   fail before test-tool invocation.
3. Scheme, test-plan, workflow, and workflow-reachable runner changes make stale
   evidence fail before test-tool invocation.
4. Refreshed evidence restores the runner preflight without introducing an
   unstable self-reference through the validator implementation.
5. Coverage must not invoke Xcode or Swift toolchain-version commands before the
   canonical inventory preflight succeeds.
6. Internal phase CLI entry points must run the same fixed preflight before their
   requested function.
7. `canonicalDeterministicCount` must be an integer equal to the four non-UI
   collection counts and the explicit plan total.
8. Persistent fingerprint drift after preflight must be rejected by a separate
   postflight after all four phases succeed and before final summary/exit 0.

## Acceptance criteria

- The canonical runner invokes `Scripts/validate-app-automation-plan.rb` before
  simulator discovery and all Xcode/SwiftPM discovery or test commands.
- A missing validator, missing inventory, stale fingerprint, or any validator
  nonzero status fails immediately and preserves its log.
- Failure diagnostics never print environment or secret values.
- Unit and coverage runs use the same mandatory preflight; there is no bypass flag.
- Coverage does not invoke `xcodebuild -version` or `swift --version` when the
  canonical runner rejects stale inventory.
- Direct internal phase CLI invocation cannot reach simulator discovery without
  the fixed preflight.
- A coverage run directory that already contains any entry fails before unit,
  provenance, Xcode, Swift, or `xcrun`; an absent or existing empty directory is
  accepted.
- The coverage log path must be a real directory, not an empty, nonempty, or broken
  symlink. A run atomically owns an empty directory with
  `.app-coverage-run.lock`; concurrent or residual ownership fails before tools.
- Unit preflight deletes the exact prior success marker before validation and
  atomically writes the current-run marker only after success. Coverage version
  and export commands require that marker.
- The validator binds `canonicalDeterministicCount` to the four non-UI collections
  and `canonicalDeterministicCount=2069` in the plan.
- A successful four-phase run revalidates inventory into an independent
  `postflight/inventory-validation.log`; persistent drift makes the final gate
  nonzero.
- Fail-closed probes cover App tests, Package tests, scheme/test plan, workflow, and
  a workflow-reachable runner and prove fake test tools were not invoked.
- Refreshed structured evidence records `MavioTests=1340`,
  `MavioInteractionUITests=8`, `MavioNetworkTests=673`,
  `MavioTennisAnalysis=29`, `MavioBackendSmokeTests=27`, and canonical total
  `2069`.
- Focused probes, shell/Ruby syntax checks, live preflight, and scoped
  `git diff --check` pass.

## Verification

The parent P0-03 ticket owns the final full coverage rerun; this ticket
intentionally does not run it.

## Implementation

- `Scripts/run-app-unit-tests.sh` uses fixed repository paths for the validator and
  structured inventory. It has no preflight bypass environment variable.
- Before printing or starting any test phase, the runner validates that both inputs
  and Ruby exist, invokes the validator with gems disabled, and retains complete
  diagnostics at `preflight/inventory-validation.log`.
- Any nonzero validator status is returned immediately. Simulator discovery,
  Xcode test discovery/execution, and SwiftPM discovery/execution therefore never
  start against stale evidence.
- Internal `__run_phase` invocations execute the same fixed preflight before the
  requested function. The four-phase parent runs the fixed validator again as
  postflight before its final summary and success status.
- The coverage collector invokes this exact runner with
  `MAVIO_APP_ENABLE_COVERAGE=1` and records Xcode/Swift versions only after the
  canonical gate succeeds, so a stale preflight starts neither version tool.
- Before preflight or provenance work, coverage rejects a nonempty run directory.
  Unit preflight removes the precise success marker first and atomically replaces
  it only after validation; coverage requires that marker before version or
  `xccov` export.
- Coverage uses the canonical runner's fixed `__validate_inventory` seam before
  provenance capture, then runs the full canonical gate. Initial stale inventory
  therefore cannot indirectly invoke `xcrun` through provenance tooling.
- Coverage rejects any final-path symlink before using BSD `find`, then atomically
  creates `.app-coverage-run.lock` inside the real empty directory. An EXIT trap
  removes only the owned empty lock directory; it never deletes user artifacts.
  Concurrent acquisition and a residual lock both remain fail-closed.
- The plan documents this canonical boundary and the structured evidence retains
  the existing 1,340 / 8 / 673 / 29 / 27 inventory and 2,069 deterministic total.
- The plan validator requires `canonicalDeterministicCount` to be a nonnegative
  integer equal to `MavioTests + MavioNetworkTests + MavioTennisAnalysis +
  MavioBackendSmokeTests` and to the explicit plan marker.
- The validator and its own probe remain excluded from the source fingerprint to
  avoid validation self-reference. The canonical runner remains workflow-reachable
  and fingerprinted, so changing its preflight or test selection invalidates stale
  evidence.

## TDD evidence

- RED: with the validator removed from an isolated canonical-runner fixture, the
  old runner returned success and invoked fake test tools (1 run / 1 failure).
- First GREEN: the fixed-path mandatory preflight made the same probe fail before
  any fake test tool and retained the missing-validator diagnostic.
- Expanded GREEN: 4 focused runs / 79 assertions cover missing validator, missing
  inventory, App test add/remove, Package test add/remove, shared scheme change,
  test-plan change, workflow change, workflow-reachable runner change, and a
  refreshed fixture. Every stale case rejects before fake `xcrun`, `xcodebuild`, or
  `swift`.
- The refreshed fixture preserves exact collection counts
  `1340/8/673/29/27` and canonical deterministic total `2069`.
- Review remediation RED proved four gaps: stale coverage still invoked both
  version tools; direct `__run_phase list_ios_simulators` reached `xcrun`; a
  structured total of `1` passed; and a last-phase fake tool could persistently
  change a fingerprinted input while all four phases and the final gate passed.
- Remediation GREEN covers stale coverage before both version tools (1 run / 7
  assertions), direct internal CLI preflight (1 / 7), total `1`, non-integer total,
  and plan-total mismatch, plus six persistent postflight mutations (1 / 66):
  App test add/remove, Package test add/remove, shared scheme change, and
  workflow-reachable runner change. All test tools execute and all four phases
  pass, but postflight rejects the evidence and the gate remains nonzero.
- Stale-artifact RED proved that a nonempty coverage directory was accepted, an
  old `.xcresult` plus old marker could make stale inventory call `xccov`, and a
  failed unit preflight left a stale marker behind.
- Stale-artifact GREEN rejects any nonempty run directory before unit/provenance
  and all Xcode/Swift/`xcrun` calls, accepts an existing empty directory, removes
  a stale marker before failed validation, and requires the atomically written
  current marker for version/export. Fresh test failure and explicit postflight
  failure still export diagnostic coverage while `evidenceAccepted=false`.
- Final filesystem RED proved an empty-directory symlink was accepted and that a
  successful empty-directory run had no atomic ownership. GREEN rejects empty,
  nonempty, and broken symlinks plus non-directory paths; a blocked first process
  visibly owns the lock while a concurrent second run invokes zero tools. Normal
  EXIT removes the lock, while a simulated abnormal residual lock and adjacent
  user artifact remain untouched and block reuse.

## Final regression evidence

After P0-03c passed its final independent Spec and Standards reviews and stopped
modifying workflow-reachable trust-root files, the inventory source fingerprint
was finally refreshed to
`767ff306870ef64c5af75d33f95d8e8096ed3d9e7323e13cb8c1f2e1e01d36c9`.
The closing regression passed:

- canonical runner probes: 16 runs / 210 assertions;
- coverage-runner delegation/provenance probes: 17 runs / 113 assertions;
- App workflow policy probes: 8 runs / 26 assertions;
- plan/inventory validator probes and the live repository validator;
- live workflow policy;
- Bash/Ruby syntax and scoped `git diff --check`.

The live evidence records `MavioTests=1340`, UI `8`, Packages `673/29/27`,
`xcodeDisabledTests=0`, and canonical deterministic total `2069`. The canonical
runner probes execute the real repository validator before their fake
Simulator/Xcode/SwiftPM tools, providing a real preflight without rerunning the
parent ticket's final full coverage gate.

## Independent review

- Final Spec review: PASS, no unresolved P0-P3 findings.
- Final Standards review: PASS, no unresolved P0-P3 findings.
- Reviewed closing evidence: fingerprint
  `767ff306870ef64c5af75d33f95d8e8096ed3d9e7323e13cb8c1f2e1e01d36c9`;
  canonical runner 16 runs / 210 assertions; coverage runner 17 / 113; workflow
  policy 8 / 26; live plan/workflow validators, syntax, and scoped diff checks
  all PASS.
