> Superseded by `docs/superpowers/issues/2026-06-19-network-p2-p3-hardening.md` and `docs/superpowers/issues/2026-06-19-network-strict-remediation.md`. This file is retained for audit history only; do not treat it as the current live backlog.

# MavioNetwork Hardening Execution Local Issues

Status: superseded-by-later-hardening

Issue tracker status: local markdown fallback. This workspace has no `.git`, remote, `AGENTS.md`, `CLAUDE.md`, or `docs/agents/` issue tracker configuration, so these issues are tracked locally.

## Issue 1: Fix Refresh Cancellation Side Effects

**Type:** AFK

**Blocked by:** None - can start immediately

**What to build**

Make refresh cancellation cooperative and side-effect free. A pre-cancelled caller must not start refresh work, all-waiter cancellation must stop accepting waiters for the cancelled flight, and retry loops must stop when cancellation is observed.

**Acceptance criteria**

- [x] Pre-cancelled `refreshTokenIfNeeded()` throws `CancellationError`.
- [x] Pre-cancelled `refreshTokenIfNeeded()` does not call `refreshToken()`.
- [x] Refresh retry checks cancellation before each attempt, after provider return, and before retrying after a transient error.
- [x] A cancelled flight does not accept later waiters.
- [x] A later refresh after all waiters cancel starts a new flight.
- [x] Refresh task does not strongly capture the coordinator actor.

## Issue 2: Lock Request Safety Invariants

**Type:** AFK

**Blocked by:** Issue 1

**What to build**

Make endpoint request descriptors immutable, reject Mavio dot-segment paths, and disable shared cookies by default while preserving explicit cookie opt-in.

**Acceptance criteria**

- [x] `Endpoint` public stored properties are immutable.
- [x] Mavio dynamic paths reject raw `.` / `..` segments.
- [x] Mavio dynamic paths reject percent-decoded `.` / `..` segments.
- [x] Default custom sessions do not set or accept shared cookies.
- [x] Explicit cookie opt-in uses shared cookie storage and default cookie handling.

## Issue 3: Introduce Managed URLSession Ownership

**Type:** AFK

**Blocked by:** Issue 2

**What to build**

Replace custom session factories that return bare `URLSession` with a managed owner that exposes the session and owns invalidation.

**Acceptance criteria**

- [x] Package custom session factory returns a managed session owner.
- [x] App custom session facade returns the managed owner.
- [x] The owner exposes `urlSession`.
- [x] The owner supports `invalidateAndCancel()`.
- [x] The owner supports `finishTasksAndInvalidate()`.
- [x] App shared client holds the owner for the process lifetime.
- [x] Existing custom-session tests migrate to the owner API.

## Issue 4: Bound Error Payloads And Add Safe Diagnostics

**Type:** AFK

**Blocked by:** Issue 1

**What to build**

Keep raw error payload semantics but cap retained response bodies at 256 KiB and expose a safe diagnostic summary for logging/analytics.

**Acceptance criteria**

- [x] `.unauthorized`, `.backend`, and `.httpStatus` store at most 256 KiB of raw data.
- [x] Backend envelopes within the limit still decode normally.
- [x] Oversized bodies are truncated deterministically.
- [x] A safe diagnostic summary omits raw body contents.
- [x] `localizedDescription` never includes raw body bytes.

## Issue 5: Concurrency And Public API Cleanup

**Type:** AFK

**Blocked by:** Issues 1-4

**What to build**

Tighten Sendable correctness, remove shared mutable formatter state, and preserve `invalidResponse` classification for progress upload invalid-response paths.

**Acceptance criteria**

- [x] `Endpoint<Response>` requires `Response: Sendable`.
- [x] `ResponseDecoder<Response>` requires `Response: Sendable`.
- [x] App and test response models compile under the new Sendable constraints.
- [x] `X-Client-Time` uses no shared mutable formatter.
- [x] Progress upload invalid response surfaces as `NetworkError.invalidResponse`, not `requestFailed(invalidResponse)`.

## Issue 6: Upload Regressions, Dead Code, And Docs

**Type:** AFK

**Blocked by:** Issues 1-5

**What to build**

Fill upload regression gaps, remove dead code, and update stale network wiring documentation.

**Acceptance criteria**

- [x] Missing upload file path does not crash progress reporting.
- [x] External `.uploadFile` 401 maps to `.httpStatus`.
- [x] True session + true file + pipeline progress path reports completion.
- [x] `URLSessionNetworkSession.isDebugMode` dead field is removed.
- [x] `redactedHeaders` dead helper is removed.
- [x] Wiring docs no longer mention `.gcsResumableChunk`.

## Issue 7: Final Verification And Review

**Type:** AFK

**Blocked by:** Issues 1-6

**What to build**

Run full verification and final review after all implementation slices land.

**Acceptance criteria**

- [x] `swift test --package-path Packages/MavioNetwork` passes.
- [x] App wiring tests are run when the available environment supports them.
- [x] Removed symbols are absent from active source and current docs.
- [x] Final spec-compliance review reports no gaps.
- [x] Final code-quality review reports no open P0/P1/P2 findings.

## Deferred Issue A: Split App Auth Failure From Token Refresh

**Type:** HITL

**Blocked by:** Current hardening completion

**What to build**

Design a separate App auth-failure seam so the package token refresh interface no longer directly owns session clearing or UI navigation side effects.

## Deferred Issue B: Type External Destination Host Policies

**Type:** HITL

**Blocked by:** Current hardening completion

**What to build**

Design a typed external destination policy system for GCS, Gemini, and future third-party upload URLs.
