# Android Auth Ownership API Decision

Status: complete

## What to decide

`NetworkClient` currently separates network session ownership from transport ownership, but still closes `authSession as? AutoCloseable`. If a borrowed-session client receives a shared closeable auth session, closing one client can close auth used by another client.

## Options

- Core never closes injected custom auth sessions; app-owned wrappers own teardown.
- Add explicit auth ownership/lease to `NetworkClient` dependencies.
- Keep current behavior and document that closeable auth sessions must not be shared.

## Acceptance criteria

- [x] Public API ownership semantics are explicit.
- [x] Shared auth cannot be accidentally closed by a borrowed network-session client unless ownership is explicit.

## Completion notes

- Resolved by the Android app-auth lifecycle work: injected custom auth sessions are borrowed by default, app-owned wrappers own only their session-owner lease, and `closeAndDrain()` handles deterministic owned teardown.
- Tracked by final review phase 5 and round 2 phase 4.

## Blocked by

None.
