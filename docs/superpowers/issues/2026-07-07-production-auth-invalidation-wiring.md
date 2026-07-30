# Production Auth Invalidation Wiring

Status: complete

## What to build

Wire production shared auth coordinators on iOS and Android to the existing app invalidation path so terminal shared-session invalidation is observable by the app layer.

This issue covers wiring only. The product-state decision is tracked by `2026-07-07-production-auth-invalidation-hitl.md` and resolved as login-required app state by `2026-07-08-auth-invalidation-app-state-parity.md`.

## Acceptance criteria

- [x] iOS production `NetworkClient` factory passes a `sessionInvalidationHandler` that invokes `UserCore.shared.setLoginVC()`.
- [x] Android production `MavioAPIClient` factory passes a `sessionInvalidationHandler` that invokes `UserCore.shared.setLoginVC()`.
- [x] Tests or source-shape guards fail if production factories fall back to the no-op default handler.

## Blocked by

None - can start immediately.
