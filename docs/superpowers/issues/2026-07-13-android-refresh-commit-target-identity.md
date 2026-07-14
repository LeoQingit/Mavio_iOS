# Bind Android refresh commit authorization to its target session

Status: complete
Priority: P1

## What to build

Prevent a refresh commit authorization created for one advanced auth session from authorizing a commit into another session. Authorization must remain valid for its exact refresh result and exact target object only.

## Acceptance criteria

- [x] A closed foreign `CoordinatedAuthSession` rejects a result authorized by another session, even when the refresh ID matches.
- [x] The originating session still completes its close-authorized in-flight commit.
- [x] The foreign session commit callback is not invoked.
- [x] The production app auth adapter validates against the exact `CoordinatedAuthSession` target, so close after low-level commit authorization still returns the committed token.
- [x] The legacy opt-in overload remains source-compatible but fails closed; the target-aware overload is available under the same integration opt-in.
- [x] No stable app-facing API or retry behavior changes.
- [x] Focused network/app tests and full Android network/app gates pass.

## Blocked by

None - can start immediately.

## Resolution

The authorization now carries the exact refresh target, the legacy overload fails closed, and the production app callback weakly binds and supplies its exact `CoordinatedAuthSession`. The core cross-session regression, app close-race regression, 214 required app tests, and 236 full app tests passed; two independent reviewers approved the final integration.
