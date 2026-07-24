# Capture full-App coverage and add the PR unit workflow

Status: checkpoint-ready
Labels: test-automation, ios, coverage, ci
Priority: P0
Phase: P0
Parent: `docs/app-automation-test-plan.md`
Depends on: `docs/superpowers/issues/2026-07-23-app-auto-p0-02-canonical-local-unit-gate.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-03a-account-admission-coverage-race.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-03b-apple-revoke-coverage-race.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-03c-merge-gate-codeowners.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-03d-coverage-worktree-provenance.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-03e-inventory-preflight-gate.md`, `docs/superpowers/issues/2026-07-23-app-auto-p0-03f-runtime-discovery-count-binding.md`

## Goal

Capture a reproducible whole-App coverage baseline and make the canonical local gate
the thin source of truth for PR CI.

## Scope

- Collect coverage from complete `MavioTests`, not a network-only subset.
- Export xcresult/xccov evidence and toolchain/commit metadata.
- Record baseline before setting whole-App thresholds; do not change the existing
  network critical-path thresholds.
- Add an App PR workflow that invokes local runners and uploads evidence on failure.

## TDD slices

1. Make coverage-result parser fixtures fail for empty/test-inflated evidence.
2. Capture and document the real baseline.
3. Add a static workflow check that fails until CI calls only the canonical runner.
4. Add the thin workflow and make the check pass.

## Verification

- Run the coverage collector locally.
- Validate workflow syntax/static policy.
- Poison missing result and zero-test paths.

## Acceptance criteria

- Coverage artifacts exclude test/generated code according to a documented rule.
- The workflow has no real-backend dependency or secret.
- Missing artifacts, skipped execution, and parse failure cannot turn green.
- Existing required network checks and semantics remain intact.

## Review focus

Review coverage integrity, workflow path coverage, artifact retention, and branch-check
compatibility.

## Implementation

- `Scripts/run-app-unit-tests.sh` now accepts the validated
  `MAVIO_APP_ENABLE_COVERAGE=0|1` contract. Only the real `MavioTests` execution gets
  `-enableCodeCoverage YES`; enumeration and all SwiftPM phases retain their existing
  semantics.
- `Scripts/run-app-coverage.sh` calls that canonical runner with a separate coverage
  log root. It preserves the App `.xcresult`, exports raw xccov JSON/text, writes
  commit/Xcode/Swift/duration metadata, and delegates product-source aggregation to
  `Scripts/summarize-app-coverage.rb`.
- The summarizer uses xccov file evidence for the exact `Mavio.app` target. It includes
  only repository `Mavio/` sources and excludes all other targets, sources outside
  `Mavio/`, `Generated/`, `DerivedSources/`, `*.generated.swift`, and
  `*+Generated.swift`. It fails on empty/malformed evidence, a missing product target,
  invalid counters, duplicate paths, no product files, or zero executable product
  lines. It records a baseline only; no whole-App threshold is enforced.
- A failed canonical gate may still export diagnostic coverage from its preserved
  result bundle, but `run-app-coverage.sh` returns the canonical nonzero status. A
  missing/empty result, xccov failure, empty report, or summarizer failure also remains
  nonzero.
- `.github/workflows/app-unit.yml` covers every pull request, pushes to `main`, and
  manual dispatch without path filters. Its two macOS jobs call only
  `Scripts/run-app-unit-tests.sh` and `Scripts/run-app-coverage.sh` for test execution.
  Both upload their complete log trees under `always()` with
  `if-no-files-found: error`; neither job has a secret or live-backend dependency.
- `Scripts/validate-app-unit-workflow.rb` protects the trigger, pinned actions,
  canonical commands, fail-closed shells/artifacts, log roots, and no-secret/no-live
  policy.
- P0-03c adds both App job names to the fail-closed required-check verifier and
  protects the complete App automation trust root with `.github/CODEOWNERS`. This is
  complete repository policy; the matching remote branch-protection settings remain
  a separately recorded P0-04 HITL.
- P0-03d captures and validates a content-derived worktree manifest before execution,
  recaptures it after the canonical gate, and rejects evidence unless HEAD, dirty
  state, digest, recursively captured submodules, and manifest entries remain stable.
  Coverage metadata schema 2 records this provenance and an explicit
  `evidenceAccepted` decision.
- The App inventory fingerprint was refreshed because the new workflow, referenced
  runners, P0-03a/P0-03b test changes, and P0-03c/P0-03d trust/provenance changes are
  fingerprint inputs. Current structured discovery records `MavioTests=1340`, the
  unchanged Package counts, and 2,069 total deterministic canonical tests in
  `docs/app-automation-test-inventory.json`.

## TDD evidence

- Canonical runner RED: both coverage probes failed because an invalid value was
  accepted and the App execution lacked `-enableCodeCoverage YES`. GREEN: the complete
  runner suite reports 9 runs / 51 assertions.
- Summarizer REDs covered the missing CLI, malformed JSON, a report containing only a
  test target, test-target inflation, and the real Xcode 26.6 object-root
  `{ "targets": [...] }` shape. GREEN: 5 runs / 23 assertions, including an explicit
  zero-executable-product-lines poison probe.
- Workflow REDs covered the missing validator and a quoted `continue-on-error` value
  that initially masked execution. GREEN: 7 runs / 21 assertions, including malformed
  YAML, missing/ignored artifacts, path filters, and a live-backend secret.
- Coverage runner RED: a failed canonical gate returned before exporting its preserved
  `.xcresult`. GREEN: 1 run / 7 assertions proves diagnostic export occurs while the
  runner stays failed.
- P0-03c adversarial probes reject missing/overridden/untrusted CODEOWNERS entries,
  missing App contexts, non-GitHub-Actions checks, non-strict protection, malformed
  rulesets, and write-capable remote API use.
- P0-03d probes cover staged, unstaged, untracked and recursively dirty-submodule
  provenance, ignored/build exclusions, invalid/deinitialized gitlinks, manifest
  forgery, and source drift during a gate. The final suites report 10 runs / 96
  assertions and 8 runs / 44 assertions per fixed seed.

## Initial blocked verification evidence (2026-07-23)

Static commands:

```bash
bash -n Scripts/run-app-unit-tests.sh Scripts/run-app-coverage.sh
ruby Scripts/run-app-unit-tests-tests.rb
ruby Scripts/summarize-app-coverage-tests.rb
ruby Scripts/run-app-coverage-tests.rb
ruby Scripts/validate-app-unit-workflow-tests.rb
ruby --disable=gems Scripts/validate-app-unit-workflow.rb
ruby Scripts/validate-app-automation-plan.rb
```

Real collector command:

```bash
MAVIO_APP_COVERAGE_LOG_DIR="$PWD/.app-test-logs/coverage/p0-03-real-20260723-r2" \
  Scripts/run-app-coverage.sh
```

Toolchain/commit: Xcode 26.6 (17F113), Swift 6.2.3,
`5bd5e9e9cf273a944bea8f663416c9039b80d63b`.

The real run completed in 143 seconds and retained evidence at
`.app-test-logs/coverage/p0-03-real-20260723-r2/`.

| Phase | Executed | Passed | Allowed skips | Failed | Duration |
| --- | ---: | ---: | ---: | ---: | ---: |
| `MavioTests` with coverage | 1,337 | 1,330 | 5 | 2 | 89s |
| `MavioNetwork` | 673 | 673 | 0 | 0 | 48s |
| `MavioTennisAnalysis` | 29 | 29 | 0 | 0 | 3s |
| `MavioBackendSmoke` | 27 | 27 | 0 | 0 | 2s |

The preserved raw report produced this diagnostic, non-green baseline:

```text
Mavio.app: 61.71% (26678/43234)
Included product source files: 105
Excluded files: 0
Threshold enforced: false
```

The raw report, summary, metadata, full test-result JSON, and focused failure-result
JSON are under the run's `artifacts/` directory. The diagnostic postprocess provenance
is `artifacts/diagnostic-postprocess.json`.

## Resolved blocking dependencies (historical)

Coverage instrumentation initially exposed two deterministic async-test races. They passed in the
non-coverage P0-02 gate, fail in both complete coverage runs, and fail together in a
focused coverage run. P0-03 correctly remained blocked while the required coverage
job failed closed.

Exact identifiers and assertions:

1. `MavioTests/AccountAdmissionTests/testAdmissionOwnedTransientFlightShowsExactLoadingToastOnce()`
   — `MavioTests/AccountAdmissionTests.swift:187`, toast sleep invocation count is 2
   instead of the expected baseline plus 1.
2. `MavioTests/AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication()`
   — `MavioTests/AuthenticationFlowModelTests.swift:1185`, actual events are
   `["begin", "signIn", "commit", "generation"]`; expected also contains `"revoke"`.

Focused reproduction:

```bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'id=6B868684-350A-4714-A9BA-B0528C4D0025' \
  -only-testing:'MavioTests/AccountAdmissionTests/testAdmissionOwnedTransientFlightShowsExactLoadingToastOnce()' \
  -only-testing:'MavioTests/AuthenticationFlowModelTests/testAppleFailedDurableCommitRevokesAndStaysInAuthentication()' \
  -parallel-testing-enabled NO \
  -enableCodeCoverage YES \
  -resultBundlePath .app-test-logs/coverage/p0-03-focused-failures.xcresult \
  CODE_SIGNING_ALLOWED=NO
```

P0-03a and P0-03b repaired these races and completed independent Spec and Standards
review with no unresolved P0-P3 finding. No retry, skip, or coverage exclusion was
added to P0-03.

## Pre-provenance accepted verification (superseded)

Current-worktree structured discovery:

- `MavioTests=1340`;
- `MavioInteractionUITests=8`;
- `MavioNetworkTests=673`;
- `MavioTennisAnalysis=29`;
- `MavioBackendSmokeTests=27`;
- Xcode disabled tests: 0;
- deterministic canonical total excluding UI: 2,069.

Discovery evidence is retained at `.app-test-logs/inventory/p0-03-final/`. The plan,
inventory JSON, and recalculated fingerprint
`87f1d2d326f35ab2b09b7510e6cf7ce78275b94ed25909300f645f92a29b25c5`
pass `Scripts/validate-app-automation-plan.rb`.

Final collector command:

```bash
MAVIO_IOS_TEST_DESTINATION='platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
MAVIO_APP_COVERAGE_LOG_DIR="$PWD/.app-test-logs/coverage/p0-03-final-20260723" \
  Scripts/run-app-coverage.sh
```

Result: **PASS**, exit 0 in 122 seconds.

| Phase | Discovered/executed | Passed | Allowed skips | Failed | Duration |
| --- | ---: | ---: | ---: | ---: | ---: |
| `MavioTests` with coverage | 1,340 / 1,340 | 1,335 | 5 | 0 | 74s |
| `MavioNetwork` | 673 / 673 | 673 | 0 | 0 | 43s |
| `MavioTennisAnalysis` | 29 / 29 | 29 | 0 | 0 | 2s |
| `MavioBackendSmoke` | 27 / 27 | 27 | 0 | 0 | 2s |

Accepted whole-App product-source baseline:

```text
Mavio.app: 61.67% (26670/43248)
Included product source files: 105
Excluded files: 0
Threshold enforced: false
```

Final evidence is retained at
`.app-test-logs/coverage/p0-03-final-20260723/`. Its `metadata.json` records
`unitGateStatus=0`, `coverageExportStatus=0`, `coverageExported=true`, the commit and
toolchain files, and the 122-second duration. Raw xccov JSON/text, filtered
JSON/text summaries, the complete `.xcresult`, structured test results, phase
summaries, and full logs are all present.

Final static regression:

- evidence verifier probes: 12 runs / 43 assertions;
- canonical runner probes: 9 runs / 51 assertions;
- coverage summarizer probes: 5 runs / 23 assertions;
- coverage runner probes: 1 run / 7 assertions;
- workflow policy probes: 7 runs / 21 assertions;
- plan validator probes, live workflow policy, live plan/fingerprint validation,
  Bash/Ruby syntax checks, and `git diff --check`: PASS.

The functional and Spec acceptance criteria are satisfied. The workflow remains
independent of live backend secrets, missing/zero/malformed evidence remains fail
closed, and existing network coverage thresholds and runner semantics were not
changed. Final Standards acceptance remains blocked by the findings below.

## Standards re-review remediation

The initial Standards review result was **FAIL** with these findings:

1. **P1 — required merge checks are not proven.** The new App workflow is not yet
   included in the required-check verifier, so the repository cannot prove that
   `App deterministic unit gate` and `App coverage baseline` prevent a merge.
2. **P1 — CI trust-root files lack CODEOWNERS protection.** The App canonical runners,
   coverage parser, evidence verifier, policy validators, plan, and inventory can be
   modified without a trusted-owner review requirement, allowing the gate to be
   weakened together with its verifier.
3. **P2 — dirty-worktree provenance is incomplete.** Coverage metadata records only
   the HEAD commit SHA, while the accepted baseline was produced from a dirty
   worktree. The recorded commit therefore does not uniquely identify the sources,
   tests, scripts, and submodule state that actually ran.

Resolution dependencies:

- P0-03c:
  `docs/superpowers/issues/2026-07-23-app-auto-p0-03c-merge-gate-codeowners.md`
  adds the App required checks to fail-closed branch-protection verification and
  protects the automation trust root with CODEOWNERS.
- P0-03d:
  `docs/superpowers/issues/2026-07-23-app-auto-p0-03d-coverage-worktree-provenance.md`
  binds coverage metadata to a stable digest of the tested worktree and dirty
  submodules.

Resolution:

- P0-03c is `complete-for-repo`; independent Spec and Standards reviews both passed
  with no unresolved P0-P3 finding. The required-context and CODEOWNERS repository
  policy is now fail-closed.
- P0-03d is `complete`; independent Spec and Standards reviews both passed with no
  unresolved P0-P3 finding. Coverage evidence is now bound to stable dirty-worktree
  and recursive-submodule provenance.

The remote repository has not yet enabled the new required contexts or CODEOWNERS
review. That owner-only configuration is a P0-04 HITL and is not represented here as
active merge enforcement.

## Final provenance-bound accepted verification (2026-07-23)

After P0-03c/P0-03d source stabilization, structured discovery was rerun:

- `MavioTests=1340`;
- `MavioInteractionUITests=8`;
- `MavioNetworkTests=673`;
- `MavioTennisAnalysis=29`;
- `MavioBackendSmokeTests=27`;
- Xcode disabled tests: 0;
- deterministic canonical total excluding UI: 2,069.

Discovery evidence is retained at
`.app-test-logs/inventory/p0-03-trust-provenance-final/`. The refreshed source
fingerprint is
`a51ab781f55479e3359c8be13dc9c4861465696adf4850f77f6f8e42c3782428`;
the live plan/inventory validator passes.

Final collector command:

```bash
MAVIO_IOS_TEST_DESTINATION='platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
MAVIO_APP_COVERAGE_LOG_DIR="$PWD/.app-test-logs/coverage/p0-03-provenance-final-20260723" \
  Scripts/run-app-coverage.sh
```

Result: **PASS**, exit 0 in 121 seconds.

| Phase | Discovered/executed | Passed | Allowed skips | Failed | Duration |
| --- | ---: | ---: | ---: | ---: | ---: |
| `MavioTests` with coverage | 1,340 / 1,340 | 1,335 | 5 | 0 | 77s |
| `MavioNetwork` | 673 / 673 | 673 | 0 | 0 | 38s |
| `MavioTennisAnalysis` | 29 / 29 | 29 | 0 | 0 | 2s |
| `MavioBackendSmoke` | 27 / 27 | 27 | 0 | 0 | 2s |

Accepted whole-App product-source baseline:

```text
Mavio.app: 61.67% (26669/43248)
Included product source files: 105
Excluded files: 0
Threshold enforced: false
```

Evidence is retained at
`.app-test-logs/coverage/p0-03-provenance-final-20260723/`. Metadata schema 2 records:

```text
headCommit=5bd5e9e9cf273a944bea8f663416c9039b80d63b
worktreeDirty=true
worktreeDigest=c76d31bb5299df35217b610e9574508a5bf8a9dd3c2151f6609e1be8fbf16249
provenanceStatus=0
provenanceStable=true
evidenceAccepted=true
unitGateStatus=0
coverageExportStatus=0
coverageExported=true
```

The pre/post manifests are respectively
`artifacts/worktree-provenance.json` and
`artifacts/worktree-provenance-after.json`; both validate against the repository and
compare equal. They contain 650 top-level entries. The recursively captured
`Packages/MavioNetwork` entry is dirty but stable, with expected/current commit
`581ed4624eb67ec7f27c3cde616e6e1ed551df76` and digest
`78afdccfef36f5744085c510126271b06bbd0ecc77ed74e10521c4a4d3e78bc9`.

Final local regression:

- evidence verifier: 12 runs / 43 assertions;
- canonical runner: 9 runs / 51 assertions;
- coverage summarizer: 5 runs / 23 assertions;
- workflow policy: 8 runs / 26 assertions;
- provenance: 10 runs / 96 assertions for each seed 17, 31415 and 65535;
- provenance-aware coverage runner: 8 runs / 44 assertions for each of the same
  seeds;
- plan probes, branch-protection probes, local CODEOWNERS verification, real
  provenance capture/validation, live workflow/plan validation, Bash/Ruby syntax,
  and `git diff --check`: PASS.

Read-only remote verification is intentionally non-green:

```text
error: LeoQingit/Mavio_iOS/main is missing required GitHub Actions check
App deterministic unit gate with up-to-date branch protection
```

It returned status 1 and is retained at
`.app-test-logs/policy/p0-03-remote-verifier.log`. No remote mutation was attempted.
The remote required checks/up-to-date policy/CODEOWNERS review remain a P0-04 HITL;
this does not invalidate P0-03's completed repository implementation or its
provenance-accepted local evidence.

## Final Standards remediation (resolved)

The two findings from the last blocked review have been remediated:

1. P0-03c is `complete-for-repo` after implementing GitHub-compatible CODEOWNERS
   basename matching and adversarial override probes. Its final independent Spec and
   Standards reviews both pass with no unresolved P0-P3 finding.
2. P0-03e is `complete` after making structured inventory validation a mandatory,
   non-bypassable coverage preflight plus canonical unit preflight and postflight.
   It also rejects stale, symlinked, reused, and concurrent-run evidence. Its final
   independent Spec and Standards reviews both pass with no unresolved P0-P3
   finding.

P0-03d remains `complete`, with final independent Spec and Standards reviews passing.
The parent integration below reruns the complete stabilized repository surface.

## Final canonical-preflight provenance-bound verification (2026-07-23)

Fresh structured discovery records:

- `MavioTests=1340`;
- `MavioInteractionUITests=8`;
- `MavioNetworkTests=673`;
- `MavioTennisAnalysis=29`;
- `MavioBackendSmokeTests=27`;
- Xcode disabled tests: 0;
- deterministic canonical total excluding UI: 2,069.

Discovery evidence is retained at
`.app-test-logs/inventory/p0-03-parent-final-20260723/`. The stabilized source
fingerprint is
`767ff306870ef64c5af75d33f95d8e8096ed3d9e7323e13cb8c1f2e1e01d36c9`;
the live plan/inventory validator passes.

The collector was run from a previously nonexistent directory:

```bash
MAVIO_IOS_TEST_DESTINATION='platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
MAVIO_APP_COVERAGE_LOG_DIR="$PWD/.app-test-logs/coverage/p0-03-canonical-preflight-parent-final-20260723" \
  Scripts/run-app-coverage.sh
```

Result: **PASS**, exit 0 in 138 seconds. Coverage initial inventory preflight,
canonical unit preflight, and canonical unit postflight all passed. Their logs and
success markers are retained under `coverage-preflight/preflight/`,
`unit/preflight/`, and `unit/postflight/`.

| Phase | Discovered/executed | Passed | Allowed skips | Failed | Duration |
| --- | ---: | ---: | ---: | ---: | ---: |
| `MavioTests` with coverage | 1,340 / 1,340 | 1,335 | 5 | 0 | 82s |
| `MavioNetwork` | 673 / 673 | 673 | 0 | 0 | 48s |
| `MavioTennisAnalysis` | 29 / 29 | 29 | 0 | 0 | 3s |
| `MavioBackendSmoke` | 27 / 27 | 27 | 0 | 0 | 3s |

The deterministic phases discovered and executed 2,069 / 2,069 tests with no
failures. Accepted whole-App product-source coverage is:

```text
Mavio.app: 61.67% (26670/43248)
Included product source files: 105
Excluded files: 0
Threshold enforced: false
```

Metadata schema 2 records:

```text
headCommit=5bd5e9e9cf273a944bea8f663416c9039b80d63b
worktreeDirty=true
worktreeDigest=2066c92a41e63e8fd6904fd738f339c1be7d6a3e8517af535a58862c04e200f1
provenanceStatus=0
provenanceStable=true
evidenceAccepted=true
unitGateStatus=0
coverageExportStatus=0
coverageExported=true
durationSeconds=138
```

Both provenance manifests validate against the repository and compare equal. Their
SHA-256 is
`6289ae7ab606c6d3341bab2b92bb35d7dbd158487f4f786e714e4f578b20e208`.
The metadata SHA-256 is
`e09f3c81d6da8bf40b742a64ab831fa802918ba0536b434e40a27965e58d7175`,
and the filtered coverage-summary SHA-256 is
`7795f8c2e3703b886ac693998edac963fc6540c05727f22e6ada8724b467613b`.

Final local regression:

- evidence verifier: 12 runs / 43 assertions;
- canonical runner: 16 runs / 210 assertions;
- coverage summarizer: 5 runs / 23 assertions;
- workflow policy: 8 runs / 26 assertions;
- provenance: 10 runs / 96 assertions for each seed 17, 31415, and 65535;
- inventory- and provenance-aware coverage runner: 17 runs / 113 assertions for
  each of the same seeds;
- plan and branch-protection probes, local CODEOWNERS verification, live
  workflow/plan validation, Bash/Ruby syntax, provenance validation/comparison,
  metadata acceptance assertions, and `git diff --check`: PASS.

Read-only remote verification remains intentionally non-green:

```text
error: LeoQingit/Mavio_iOS/main is missing required GitHub Actions check
App deterministic unit gate with up-to-date branch protection
```

It returned status 1 and is retained at
`.app-test-logs/policy/p0-03-parent-final-remote-verifier.log`. No remote mutation was
attempted. The required checks, up-to-date policy, and CODEOWNERS review are still a
P0-04 HITL. This repository-local run does not claim that remote merge enforcement
is active.

## Runtime inventory-count binding remediation (resolved)

P0-03f,
`docs/superpowers/issues/2026-07-23-app-auto-p0-03f-runtime-discovery-count-binding.md`,
is `complete`. The canonical runner now rejects discovery before phase execution
unless the target allowlist, identifier uniqueness, and runtime discovered count
match the validated inventory exactly. The retained-evidence verifier independently
requires inventory expected count = discovery count = executed count.

P0-03f's final independent Spec and Standards reviews both pass with no unresolved
P0-P3 finding. Its adversarial probes cover fewer, extra, duplicate, and wrong-target
identifiers for App and all three SwiftPM phases, as well as malformed fixed-count
inventory evidence and attempted environment overrides.

## Final runtime-count-bound accepted verification (2026-07-23)

The stabilized inventory and live validator record:

- fingerprint
  `fba5a8e68d4a2b429f3de75d232c8c99f7f4fca7f4e85bbbf78388940ae9ebde`;
- `MavioTests=1340`;
- `MavioInteractionUITests=8`;
- `MavioNetworkTests=673`;
- `MavioTennisAnalysis=29`;
- `MavioBackendSmokeTests=27`;
- Xcode disabled tests: 0;
- deterministic canonical total excluding UI: 2,069.

The collector was run from a previously nonexistent directory:

```bash
MAVIO_IOS_TEST_DESTINATION='platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
MAVIO_APP_COVERAGE_LOG_DIR="$PWD/.app-test-logs/coverage/p0-03-runtime-count-final-20260723" \
  Scripts/run-app-coverage.sh
```

Result: **PASS**, exit 0 in 150 seconds. Coverage initial inventory preflight,
canonical unit preflight, and canonical unit postflight all passed.

| Phase | Expected / discovered / executed | Passed | Allowed skips | Failed | Duration |
| --- | ---: | ---: | ---: | ---: | ---: |
| `MavioTests` with coverage | 1,340 / 1,340 / 1,340 | 1,335 | 5 | 0 | 96s |
| `MavioNetwork` | 673 / 673 / 673 | 673 | 0 | 0 | 45s |
| `MavioTennisAnalysis` | 29 / 29 / 29 | 29 | 0 | 0 | 3s |
| `MavioBackendSmoke` | 27 / 27 / 27 | 27 | 0 | 0 | 3s |

The four deterministic phases expected, discovered, and executed 2,069 / 2,069 /
2,069 tests with no failures. Accepted whole-App product-source coverage is:

```text
Mavio.app: 61.72% (26691/43248)
Included product source files: 105
Excluded files: 0
Threshold enforced: false
```

Metadata schema 2 records:

```text
headCommit=5bd5e9e9cf273a944bea8f663416c9039b80d63b
worktreeDirty=true
worktreeDigest=14cc3379d2bf3f11476a8a8c6f8f0affaf572e2b6edfe850866d27e5f6d86370
provenanceStatus=0
provenanceStable=true
evidenceAccepted=true
unitGateStatus=0
coverageExportStatus=0
coverageExported=true
durationSeconds=150
```

Both provenance manifests validate against the repository and compare equal. Their
SHA-256 is
`128bd0868dc48496d5a302c4f2ea8ae8f3527a76b50379e2b18186cf6d4fbc33`.
The metadata SHA-256 is
`3bdea8859e8cfb38bcb00ed88715005643496b625e0a18165970c071a0fbbcbc`,
and the filtered coverage-summary SHA-256 is
`0914053eae74832d843d17cbe9f360ca3819686a2cfec5af44feac344c140153`.

Final local regression:

- canonical runner: 20 runs / 364 assertions;
- retained-evidence verifier: 15 runs / 119 assertions;
- coverage summarizer: 5 runs / 23 assertions;
- workflow policy: 8 runs / 26 assertions;
- provenance: 10 runs / 96 assertions for each seed 17, 31415, and 65535;
- inventory- and provenance-aware coverage runner: 17 runs / 113 assertions for
  each of the same seeds;
- plan and branch-protection probes, local CODEOWNERS verification, live
  workflow/plan validation, Bash/Ruby syntax, provenance validation/comparison,
  metadata acceptance assertions, and `git diff --check`: PASS.

The final read-only remote verification remains non-green:

```text
error: failed to read LeoQingit/Mavio_iOS/rulesets; authenticate gh with ruleset
read access
```

It returned status 1 and is retained at
`.app-test-logs/policy/p0-03-runtime-count-final-remote-verifier.log`. No remote
mutation was attempted. Remote required-check, up-to-date, and CODEOWNERS-review
enforcement remains the separate P0-04 HITL; P0-03 does not claim that remote merge
enforcement is active.

## Frozen practical checkpoint

On 2026-07-23 the user froze further adversarial P0 expansion. P0 practical
acceptance is now limited to a clean checkout, one fresh output directory, all 2,069
deterministic tests accounted for, the five explicit live-backend skips, exact
discovery/result agreement, zero failures, and valid coverage artifacts.

The retained 150-second run above satisfies the execution/count/result criteria and
records valid coverage. The later P0-03g work is retained only at its last green
truth-document provenance checkpoint; its additional symlink/TOCTOU/scope-hardening
findings are recorded as `backlog-non-blocking` and do not block P1.

A clean-checkout rerun belongs at the eventual commit/CI boundary because this shared
worktree also contains unrelated user changes. Remote merge-enforcement activation
remains a separate non-blocking HITL and is not claimed as active here.
