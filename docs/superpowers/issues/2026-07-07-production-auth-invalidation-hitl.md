Status: complete

## What to build

Decide and implement the real production app behavior for terminal auth invalidation. On 2026-07-08 the selected target semantic was: terminal auth invalidation moves both apps into a login-required app state.

## Acceptance criteria

- [x] A terminal refresh failure transitions the app to the intended logged-out or re-authentication state on iOS.
- [x] The same terminal refresh failure transitions the app to the same semantic state on Android.
- [x] Behavior tests assert the production wiring effect instead of only checking source text.

## Blocked by

Resolved by `2026-07-08-auth-invalidation-app-state-parity.md`.
