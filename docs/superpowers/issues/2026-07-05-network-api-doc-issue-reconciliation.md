Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-remediation-design.md`

## What to build

Reconcile API documentation and issue tracker drift so future agents do not act on stale SHAs, obsolete CI variable instructions, or incomplete public API decisions.

## Acceptance criteria

- [ ] Android `AuthSessionRefreshLoading` and `CoordinatedAuthSession` refresh-loading methods are documented and source-audited as supported advanced integration API.
- [ ] `makeTestingClient(...)` is documented/source-audited as supported test/debug API.
- [ ] `TransientTransportException` is documented/source-audited as supported integration/test hook.
- [ ] Stale SHA references and mutable repo-variable pin instructions in active iOS issues are corrected or marked superseded.
- [ ] Complete iOS issues no longer carry `Label: ready-for-agent`.
- [ ] Android issue files missing `Status:` receive explicit status lines.
- [ ] URL/baseURL/host parity remains documented as deferred without runtime validation changes.

## Blocked by

None - can start after runtime/API decisions in the spec remain unchanged.
