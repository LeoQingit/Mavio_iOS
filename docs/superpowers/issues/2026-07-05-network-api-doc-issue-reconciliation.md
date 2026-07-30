Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Reconcile API documentation and issue tracker drift so future agents do not act on stale SHAs, obsolete CI variable instructions, or incomplete public API decisions.

## Acceptance criteria

- [x] Android `AuthSessionRefreshLoading` and `CoordinatedAuthSession` refresh-loading methods are documented and source-audited as supported advanced integration API.
- [x] `makeTestingClient(...)` is documented/source-audited as supported test/debug API.
- [x] `TransientTransportException` is documented/source-audited as supported integration/test hook.
- [x] Stale SHA references and mutable repo-variable pin instructions in active iOS issues are corrected or marked superseded.
- [x] Complete iOS issues no longer carry stale ready-for-agent labels.
- [x] Android issue files missing `Status:` receive explicit status lines.
- [x] URL/baseURL/host parity remains documented as deferred without runtime validation changes.

## Completion notes

- Android contract docs and source audits now lock the supported API classifications for auth refresh loading, `makeTestingClient(...)`, and `TransientTransportException`.
- iOS issue drift cleanup removed stale Android SHA guidance, stale mutable Android-ref variable instructions, and completed issue labels/statuses.
- Android issue files now have explicit standard `Status:` metadata.
- No URL/baseURL/host runtime validation behavior was changed.

## Blocked by

None - can start after runtime/API decisions in the spec remain unchanged.
