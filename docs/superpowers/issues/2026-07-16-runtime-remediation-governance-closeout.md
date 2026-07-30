# Runtime Remediation Phase 5: Governance And Closeout

Status: completed

Severity: P2

Spec: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`

## Problem

The runtime fixes need exact required-test registration, mirror accuracy, and
direct controls for approved policy behavior before the batch can be declared
complete.

## Required Behavior

- [x] Repair the iOS required-test validator mirror so additions and deletions are
  both detected.
- [x] Add iOS committed ordinary-failure and terminal-progress transition controls.
- [x] Strengthen Android exhausted-retry terminal-401 coverage to assert the final
  attempt's gate identity.
- [x] Preserve post-commit progress and whole-context 429/503 semantics; do not
  modify production behavior for those observations.
- [x] Run the phase-local iOS, Android, and source/governance gates.
- [x] Complete Task 11 review closeout after all implementation tasks. The user
  explicitly cancelled an additional final whole-project multi-agent wave;
  existing task-level reviews and main-thread final gates are the recorded
  evidence.

## Acceptance

- [x] Required-test inventories contain every new sentinel exactly once.
- [x] Validator mutation tests prove missing, extra, and renamed identities fail.
- [x] All available phase-local gates pass; unavailable hardware/environment checks are
  reported explicitly.
- [x] Task 11 closeout has no unresolved P1/P2 finding in the approved batch
  scope.

## Completion Evidence

- iOS committed ordinary-failure control: package `9ff091e`, parent `e44d341`;
  package review and parent integration review both clean.
- iOS terminal-progress committed-outcome control: package `0f7ad85`, parent
  `629794d`; two package reviews and the independent parent integration review
  were clean. The live and independent required registries contain 53 ordered,
  duplicate-free identities.
- Android terminal-attempt failure-gate identity control: nested `90775d3`,
  parent `b1fe667`; nested and parent reviews clean, with 114 required identities.
- Integrated phase verification: iOS package `667/667`; Android
  `requiredNetworkTests` successful under OpenJDK 17; the iOS CI validator passed
  all registry and mutation probes when the Android checkout was intentionally
  omitted to exclude the separately tracked Android GitHub pin mismatch.
- API-26 upload runtime verification remains unavailable because no API-26
  device/image is installed; this phase did not weaken or relabel that recorded
  environment limitation.
- Final implementation revisions before this metadata-only closure: iOS root
  `8a60cbe`, iOS package `f407aee`, Android root
  `f031998`, Android network `cd8cdbd`. Both gitlinks match clean nested
  worktrees; all four revision ranges pass `diff --check`.
- Fresh final evidence: iOS package `667/667`; Android network/app required and
  full/check gates PASS; strict integrated iOS package/backend smoke/app plus
  Android JVM gate PASS; validator prints `network CI configuration ok`.
- Eight review-package artifacts are present and the 18 protected documents
  remain byte-identical. GitHub pin and provider coverage are `EXCLUDED`; API-26
  runtime is `UNAVAILABLE`, not PASS.
