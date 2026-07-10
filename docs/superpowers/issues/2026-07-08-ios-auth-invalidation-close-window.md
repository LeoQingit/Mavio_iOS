Status: ready-for-agent
Labels: bug, ios, auth, network

# iOS Auth Invalidation Close Window

## What to build

Review and, if accepted, tighten iOS auth invalidation so closing `AppAuthSessionCoordinator` before the external invalidation hook cannot leave durable `UserCore.loginRequired == true` while suppressing the external signal.

## Context

Current refresh-failure cleanup calls `clearSessionAndRequireLoginIfSessionGenerationReturningCurrentGeneration` before `beforeSetLoginVCForTesting` and the later lifecycle gate. If `close()` happens in that window, `sessionInvalidationHandler` is suppressed but durable login-required state has already been written and its notification may already have fired.

This may be acceptable if durable login-required is the canonical terminal auth state and the handler is only an auxiliary signal. If the intended close semantic is “no login-required transition after close,” split clear-token and require-login into a generation-bound two-phase operation and extend `NetworkWiringTests.testAppAuthSessionCoordinatorCloseBeforeSessionInvalidationHookEmitsNoSignal` to assert durable state/notification behavior.

## Acceptance criteria

- [ ] Product/runtime decision is explicit: close suppresses only external handler, or close suppresses durable login-required too.
- [ ] XCTest covers the selected behavior for close during `beforeSetLoginVCForTesting`.
- [ ] No stale generation can mark a newer token login-required.

## Blocked by

Maintainer decision on whether `loginRequired` is durable auth state or external invalidation signal.
