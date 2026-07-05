# Round 2 Phase 5: Docs, Fixtures, and Metadata Cleanup

Status: ready-for-agent
Label: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-review-remediation-round-2-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-review-remediation-round-2.md`

## What to build

Reconcile low-priority documentation, fixture, and issue metadata drift so later agents do not re-open resolved decisions or misread Android-only APIs as cross-platform parity.

## Acceptance criteria

- [ ] Resolved auth ownership and retained response body issues are marked complete or superseded.
- [ ] Completed phase issues do not keep stale `Label: ready-for-agent`.
- [ ] Android-only `TransientTransportException` is documented as Android-only, not parity.
- [ ] Upload-file replay fixture coverage is either added or explicitly documented as platform-local coverage.
- [ ] `git diff --check` passes.

## Blocked by

Phases 2 and 3 should complete first so docs match final behavior.
