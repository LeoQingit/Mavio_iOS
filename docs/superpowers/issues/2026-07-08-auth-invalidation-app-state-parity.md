Status: ready-for-human

## What to build

Finalize the auth invalidation product decision: terminal auth invalidation moves both apps into a login-required app state.

## Acceptance criteria

- [x] Android app-networking exposes and tests a login-required app-state signal for terminal auth invalidation.
- [x] iOS current login-required notification/UI state is retained as the target semantic.
- [x] Existing HITL/wiring issues are updated so wiring completion is not confused with product-state decision status.
- [x] Targeted Android and iOS behavior tests pass.

## Blocked by

None - can start immediately. Human selected the login-required app-state semantic on 2026-07-08.
