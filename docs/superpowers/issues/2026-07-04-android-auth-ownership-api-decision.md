# Android Auth Ownership API Decision

Status: blocked-needs-api-decision

## What to decide

`NetworkClient` currently separates network session ownership from transport ownership, but still closes `authSession as? AutoCloseable`. If a borrowed-session client receives a shared closeable auth session, closing one client can close auth used by another client.

## Options

- Core never closes injected custom auth sessions; app-owned wrappers own teardown.
- Add explicit auth ownership/lease to `NetworkClient` dependencies.
- Keep current behavior and document that closeable auth sessions must not be shared.

## Acceptance criteria

- [ ] Public API ownership semantics are explicit.
- [ ] Shared auth cannot be accidentally closed by a borrowed network-session client unless ownership is explicit.

## Blocked by

Human API/lifecycle decision.
