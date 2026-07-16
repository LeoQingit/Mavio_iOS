# Runtime Remediation Phase 5: Governance And Closeout

Status: ready-for-agent

Severity: P2

Spec: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`

## Problem

The runtime fixes need exact required-test registration, mirror accuracy, and
direct controls for approved policy behavior before the batch can be declared
complete.

## Required Behavior

- Repair the iOS required-test validator mirror so additions and deletions are
  both detected.
- Add iOS committed ordinary-failure and terminal-progress transition controls.
- Strengthen Android exhausted-retry terminal-401 coverage to assert the final
  attempt's gate identity.
- Preserve post-commit progress and whole-context 429/503 semantics; do not
  modify production behavior for those observations.
- Run all local iOS, Android, fixture, and source/governance gates.
- Dispatch a final multi-agent whole-project runtime review after all tasks.

## Acceptance

- Required-test inventories contain every new sentinel exactly once.
- Validator mutation tests prove missing, extra, and renamed identities fail.
- All available local gates pass; unavailable hardware/environment checks are
  reported explicitly.
- Final review has no unresolved P1/P2 finding in the approved batch scope.

