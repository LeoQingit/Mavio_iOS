# Auth Invalidation State-Only Contract

Status: ready-for-agent
Priority: P2
Type: AFK

## What to build

Remove the dual-platform `sessionInvalidationHandler` side-effect API and make generation-checked login-required state the sole terminal auth invalidation contract.

## Acceptance criteria

- [ ] iOS terminal auth cleanup publishes login-required state without invoking an external invalidation callback.
- [ ] Android terminal auth cleanup publishes `MavioAPIClient.loginRequiredState` without invoking an external invalidation callback.
- [ ] Successful replacement login publishes login-required `false` and cannot be overwritten by stale detached invalidation work.
- [ ] Callback fields, constructor/factory parameters, public overloads, callback-only hooks, and callback-only tests are removed on both platforms.
- [ ] Android retains the Java-callable `configureShared(DeviceInfoProvider)` entry point.
- [ ] Existing cancellation, close, refresh cleanup, and session-generation policies remain unchanged.
- [ ] Focused and full dual-platform tests plus fresh specification/concurrency reviews pass.

## Blocked by

None - owner selected the state-only contract.

## Design

See `docs/superpowers/specs/2026-07-11-auth-invalidation-state-only-design.md`.
