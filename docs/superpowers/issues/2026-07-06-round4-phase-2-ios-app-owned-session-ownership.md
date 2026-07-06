## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-round4-remediation-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-round4-remediation.md`

## What to build

Status: complete
Label: complete

Align iOS app factory session ownership with the existing core `NetworkClientSessionOwnership` contract so app-created sessions are invalidated on client close and injected sessions remain borrowed.

## Acceptance criteria

- [x] App factory clients created without a supplied `ManagedURLSession` invalidate their app-created session on `close()`.
- [x] App factory clients created with a supplied `ManagedURLSession` do not invalidate the borrowed session on `close()`.
- [x] Refresh clients created inside app dependencies use matching ownership semantics.
- [x] Focused app wiring and core network tests pass.

## Completion notes

- Added `MavioAPIClient.Dependencies.managedSessionOwnership`.
- App-created sessions default to `.owned`; injected sessions default to `.borrowed`.
- Propagated the resolved ownership into both the app client and refresh client.
- Verified with focused `NetworkWiringTests` xcodebuild tests and `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests`.

## Blocked by

- `2026-07-06-round4-phase-1-real-backend-secret-log-hardening.md`
