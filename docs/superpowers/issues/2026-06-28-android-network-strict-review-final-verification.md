Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Verify the integrated Android strict review remediation end to end. Run full Android network test gates, profile-specific checks, stale-symbol audits, whitespace checks, and final code review, then close the local remediation issues with concrete evidence.

## Acceptance criteria

- [ ] `:mavio-network:test` passes with JDK 17.
- [ ] `:mavio-app-networking:test` passes with JDK 17.
- [ ] Debug profile focused verification passes with `-Pmavio.appNetworkProfile=debug`.
- [ ] Stale reflection/internal transport audit returns no matches in app glue tests.
- [ ] App production OkHttp dependency audit returns no matches.
- [ ] Stale production-only environment wording audit returns no matches.
- [ ] Git whitespace checks pass for Android root and `mavio-network`.
- [ ] Final code review reports no unresolved Critical or Important findings.
- [ ] All issues in this remediation batch are marked complete with completion notes.

## Blocked by

- `docs/superpowers/issues/2026-06-28-android-network-redirect-contract-parity.md`
- `docs/superpowers/issues/2026-06-28-android-network-timeout-cancellation-classification.md`
- `docs/superpowers/issues/2026-06-28-android-network-close-lifecycle-remediation.md`
- `docs/superpowers/issues/2026-06-28-android-network-debug-profile-parity.md`
- `docs/superpowers/issues/2026-06-28-android-network-app-boundary-cleanup.md`
