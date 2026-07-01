> **Superseded 2026-06-19:** Use `docs/superpowers/issues/2026-06-19-network-p2-p3-final-remediation.md` as the active issue list. This strict-remediation issue set is retained only for audit history.

# MavioNetwork Strict Remediation Local Issues

Status: superseded-by-later-hardening

Issue tracker status: local markdown fallback.

## Issue 1: Session Ownership And Cookie-Safe Defaults

**Type:** AFK

**Blocked by:** None - can start immediately

## What to build

Remove unsafe default `URLSession.shared` and ignored debug flags from network session construction. Make managed session ownership explicit and self-invalidating.

## Acceptance criteria

- [x] `URLSessionNetworkSession` has no default `.shared` initializer.
- [x] `URLSessionNetworkSession` has no ignored `isDebugMode` initializer parameter.
- [x] Production clients retain `ManagedURLSession`.
- [x] Dropping a managed owner invalidates the session as a safety net.
- [x] Package and app tests cover the intended wiring.

## Issue 2: Pipeline Cancellation And Progress Relay

**Type:** AFK

**Blocked by:** Issue 1

## What to build

Make `send` cancellation side-effect free across non-cooperative sessions, refresh retry, decode, and queued upload progress.

## Acceptance criteria

- [x] Pre-cancelled `send` does not call the session.
- [x] Cancelled 401 response does not refresh or retry.
- [x] Cancellation after refresh success does not issue retry.
- [x] Custom decoder cancellation is not wrapped as decode failure.
- [x] Queued progress callbacks do not run after cancellation/completion.

## Issue 3: Bounded Error Metadata And Safe User Messages

**Type:** AFK

**Blocked by:** Issue 2

## What to build

Close remaining error retention and leakage holes.

## Acceptance criteria

- [x] Public callers cannot bypass the 256 KiB retained body cap.
- [x] Oversized backend `detail` is not retained in `BackendError`.
- [x] `localizedDescription` does not expose backend `msg`.
- [x] Diagnostics show retained and original body byte counts.
- [x] Oversized 401 bodies are not carried through refresh paths as full `Data`.

## Issue 4: Request Boundary Hardening

**Type:** AFK

**Blocked by:** Issue 3

## What to build

Make request trust boundaries explicit for Mavio headers, base URLs, external destinations, and upload URL factories.

## Acceptance criteria

- [x] Mavio requests strip the full denylist of framework-owned headers.
- [x] `NetworkEnvironment` rejects polluted base URLs.
- [x] Raw public `.external(URL)` construction is removed.
- [x] Generic external destinations require HTTPS and reject user info/fragments.
- [x] GCS/Gemini validators reject attacker subdomains.

## Issue 5: App Wiring, Regression Tests, And Docs

**Type:** AFK

**Blocked by:** Issue 4

## What to build

Lock production facade wiring and clean stale guidance.

## Acceptance criteria

- [x] `MavioAPIClient.shared` wiring is directly testable.
- [x] Public `refreshTokenIfNeeded()` failure does not notify `onRefreshFailed()`.
- [x] Wiring notes use current app facade names.
- [x] Superseded docs/issues are marked archived or superseded.
- [x] Active docs do not contain removed live API guidance.

## Issue 6: Final Verification And Review

**Type:** AFK

**Blocked by:** Issues 1-5

## Acceptance criteria

- [x] Package tests pass.
- [x] App wiring tests pass.
- [x] Removed symbol scan is clean or only hits archived historical docs.
- [x] Final spec review has no gaps.
- [x] Final code-quality review has no P0/P1/P2 findings.
