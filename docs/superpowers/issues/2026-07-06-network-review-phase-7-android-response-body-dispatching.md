Status: complete
Label: complete

## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-remediation.md`

## What to build

Move Android response body collection off OkHttp callback threads while preserving cancellation and response/body close behavior.

## Acceptance criteria

- [x] A focused OkHttp transport test proves body collection is dispatched off the callback thread.
- [x] Response and body close behavior remains covered.
- [x] Cancellation during collection still cancels the call and resumes exactly once.

## Blocked by

None - can start immediately.

## Completion notes

- Android network module: `78e53a7 fix: dispatch response body collection`
- Android network follow-up: `e5992f5 fix: report fatal response collection races`
- Historical Android root pointer at this phase completion: `ca8af5f chore: update network module after final verification`
- Added focused response body dispatcher coverage.
- Verified focused response collection, cancellation, fatal error, and call-cancel IOException tests.
- Verified Android network full test suite.
