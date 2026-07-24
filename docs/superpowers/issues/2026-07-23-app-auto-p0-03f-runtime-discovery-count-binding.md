# P0-03f Bind Runtime Discovery to the Validated Inventory

Status: complete
Labels: test-automation, ios, ci
Priority: P0
Phase: P0
Parent: `docs/superpowers/issues/2026-07-23-app-auto-p0-03-coverage-and-ci.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p0-03e-inventory-preflight-gate.md`

## Problem

The canonical runner validates the inventory fingerprint, then proves only that
execution matches runtime discovery. If enumeration silently returns fewer, more,
duplicated, or wrong-target identifiers, the smaller or substituted set can still
pass.

## Goal

Bind both pre-execution discovery and final execution evidence to the exact four
non-UI counts in the already validated, fixed repository inventory:

- `MavioTests=1340`
- `MavioNetworkTests=673`
- `MavioTennisAnalysis=29`
- `MavioBackendSmokeTests=27`

## Confirmed test seams

- `Scripts/run-app-unit-tests.sh` is the public canonical gate. After each
  enumeration/list command, its observable contract is to reject invalid runtime
  discovery before that phase's test command starts.
- `Scripts/verify-app-unit-test-evidence.rb` is the retained-evidence boundary. It
  independently requires inventory count = discovery count = result count so a
  runner change cannot accept partial evidence.

## TDD slices

1. Xcode discovery with one fewer test fails before App test execution.
2. Xcode discovery with one extra, a wrong target, or a duplicate fails before App
   test execution.
3. Repeat the same four poison cases for each SwiftPM phase before `swift test`
   execution.
4. Reject missing, malformed, wrong-schema, missing-collection, duplicate-collection,
   non-integer, zero, and negative fixed inventory counts.
5. Require the evidence verifier to reject any inventory/discovery/result count
   disagreement independently of the runner.
6. Replace small happy-path fixtures with generated identifier sets matching the
   validated `1340/673/29/27` inventory.

## Acceptance criteria

- Counts are read only from `docs/app-automation-test-inventory.json` after its
  mandatory preflight; there is no environment or numeric CLI override.
- All four required collections occur exactly once and have positive integer
  counts under schema version 1.
- Discovery rejects count mismatch, duplicate identifiers, and identifiers outside
  the phase's fixed test-target allowlist before the test command starts.
- Final verification independently requires expected = discovered = executed.
- Focused probes, the complete runner/verifier probes, syntax checks, live preflight,
  and scoped `git diff --check` pass.

## Verification

The parent P0-03 ticket owns the final complete unit/coverage gate.

## Implementation

- The evidence verifier owns a fixed phase map for the four canonical collections,
  their Xcode/SwiftPM kind, and their real test-target allowlists. It reads only
  `docs/app-automation-test-inventory.json` relative to its repository `Scripts`
  directory; there is no expected-count, inventory-path, or environment override.
- Before App execution, the canonical runner invokes the verifier in
  `--discovery-only` mode immediately after Xcode enumeration. Each SwiftPM phase
  does the same immediately after `swift test list`.
- The verifier requires schema version 1, all four collection records exactly once,
  and positive integer counts. It rejects zero discovery, duplicate identifiers,
  wrong targets, and any count other than `1340/673/29/27`.
- Final verification reads the fixed inventory again and requires the retained
  discovery and structured result identifier sets to match exactly. Its summary and
  PASS line retain the inventory-derived `expected` count alongside discovered and
  executed counts.
- Runner and verifier fixtures generate the complete inventory-sized identifier
  sets. The App fixture includes the exact five live-backend skip identifiers; the
  Tennis fixture spans its three real test modules.

## TDD evidence

- RED: an isolated valid-inventory runner fixture enumerated 1,339 App tests. The
  prior runner still started App execution and failed only later when its six-result
  fixture disagreed with discovery (1 focused run / 1 failure).
- First GREEN: the same 1,339 discovery now stops after the single Xcode enumeration
  command with `expected=1340 actual=1339` (1 / 8).
- Expanded GREEN: Xcode and all three SwiftPM phases reject one fewer, one extra,
  wrong-target, and duplicate discovery before their execution command. A forged
  `MAVIO_APP_EXPECTED_TEST_COUNT=1339` cannot override the fixed inventory.
- Verifier probes use generated `1340/673/29/27` sets and cover complete/incomplete/
  failed/skipped execution, phase-kind binding, all 16 discovery poison cases, and
  missing/malformed/wrong-schema/missing-collection/duplicate-collection/string/
  zero/negative inventory evidence.

## Regression evidence

- canonical runner probes: 20 runs / 364 assertions;
- evidence verifier probes: 15 / 119;
- coverage runner probes: 17 / 113;
- App workflow policy probes: 8 / 26;
- plan validator probes, live plan/fingerprint validator, fixed live preflight,
  Bash/Ruby syntax, and scoped `git diff --check`: PASS.
- refreshed fingerprint:
  `fba5a8e68d4a2b429f3de75d232c8c99f7f4fca7f4e85bbbf78388940ae9ebde`.

## Independent review

- Final Spec review: PASS, no unresolved P0-P3 findings.
- Final Standards review: PASS, no unresolved P0-P3 findings.
- Reviewed final evidence: fingerprint
  `fba5a8e68d4a2b429f3de75d232c8c99f7f4fca7f4e85bbbf78388940ae9ebde`;
  canonical runner 20 runs / 364 assertions; evidence verifier 15 / 119.
