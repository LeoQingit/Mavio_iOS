# Auth Invalidation State-Only Contract Design

Date: 2026-07-11

## Goal

Remove the stale asynchronous side-effect channel from terminal auth invalidation. On both platforms, login-required state becomes the only authoritative contract for session navigation and downstream app behavior.

## Problem

Both app auth coordinators atomically clear the failed session and publish login-required state, then separately invoke an unrestricted suspending `sessionInvalidationHandler` after validating epoch and generation authority. Login or close can win after that validation but before the handler performs its effect. The stale handler can then clear a replacement account, navigate a new session back to login, or touch resources after close.

No finite number of pre-invocation checks closes this window. Holding a transition mutex across external suspending code introduces reentrancy and liveness hazards. Passing an authority token and requiring a checked effect commit would add a second state machine for behavior already represented by login-required state.

## Decision

Use one state-changing channel:

- Terminal auth failure atomically clears the matching generation and publishes login-required `true`.
- Successful login/commit publishes login-required `false`.
- iOS app navigation observes `UserCore.loginRequiredNotification` and reads the actor state for initial value.
- Android app navigation observes `MavioAPIClient.loginRequiredState`.
- Remove `sessionInvalidationHandler` from both coordinators and all factories/configuration APIs.
- Remove callback-only test hooks, callback error/cancellation branches, and tests whose only contract is callback timing or invocation count.

The Android Kotlin overload accepting `sessionInvalidationHandler` is intentionally removed rather than deprecated or retained as a no-op. A no-op overload would preserve a misleading contract and allow callers to believe their side effect is authoritative.

## Runtime Invariants

- Session state and navigation authority are represented by one generation-checked state transition.
- An old epoch cannot execute a second, unrevocable invalidation side effect after a newer login or close.
- Refresh cleanup does not wait for UI, telemetry, or arbitrary app callbacks.
- Login-required state remains observable after the cleanup coroutine returns or is cancelled.
- Existing cancellation-winning auth policies and refresh failure classification remain unchanged.

## TDD Strategy

### iOS

1. Add/retain behavior tests proving terminal cleanup publishes login-required state and a newer login publishes `false` without a callback.
2. Add a source/API-shape test that rejects `sessionInvalidationHandler` and callback-only hooks in production coordinator code.
3. Remove the callback field, initializer parameter, notification method, and callback-only tests/hooks.
4. Run `NetworkWiringTests` and the full iOS test suite.

### Android

1. Add a behavior test proving terminal cleanup publishes `loginRequiredState = true` and replacement login publishes `false` through the public facade.
2. Add an API-shape/source test that rejects `sessionInvalidationHandler` in `MavioAPIClient` and `AppAuthSessionCoordinator` while preserving Java-callable `configureShared(DeviceInfoProvider)`.
3. Remove the callback from coordinator construction, dependency factories, shared configuration, and callback-only tests/hooks.
4. Run app-networking and core tests plus the public API/ABI checks.

## Non-Goals

- No authority-token callback protocol.
- No transition mutex held across external code.
- No URL/host/path/baseURL defense changes.
- No GitHub/CI configuration, TLS pinning, timeout-policy, JSON replay-freezing, privacy string, Gemini cap, or retained-error-body changes.

## Acceptance

- Neither platform contains a runtime `sessionInvalidationHandler` path.
- Terminal failure and successful replacement login are observable only through authoritative login-required state.
- Old invalidation work cannot mutate or navigate a newer session through a detached callback.
- Focused and full dual-platform tests pass, followed by independent specification and concurrency reviews.
