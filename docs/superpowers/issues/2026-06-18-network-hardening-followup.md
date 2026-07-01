> Superseded historical issue breakdown. Do not use as live API guidance; the current network hardening source of truth is `docs/superpowers/issues/2026-06-19-network-p2-p3-hardening.md`, `docs/superpowers/issues/2026-06-19-network-strict-remediation.md`, and `docs/MavioNetworkWiringNotes.md`.

Status: superseded-by-later-hardening

# MavioNetwork Follow-up Hardening Local Issues

Issue tracker status: local markdown fallback. The workspace has no `.git`, remote, `AGENTS.md`, `CLAUDE.md`, or `docs/agents/` issue tracker configuration, so these issues are not published to an external tracker.

## Issue 1: Model Endpoint Success With AcceptableStatusCodes

**Type:** AFK

**Blocked by:** None - can start immediately

**What to build**

Introduce `AcceptableStatusCodes`, add it to `Endpoint`, remove decoder capability markers, and make the generic pipeline use endpoint-declared status acceptance. Keep normal endpoints on `200...299` by default.

**Acceptance criteria**

- [ ] `AcceptableStatusCodes` supports `.success`, `.only(_:)`, `.range(_:)`, `.adding(_:)`, and `contains(_:)`.
- [ ] `Endpoint` defaults to `.success`.
- [ ] `ResponseDecoder.isBodyOnlyDecoder` no longer exists.
- [ ] Generic pipeline no longer has GCS 308/header-aware branches.
- [ ] `.empty` uses narrow-compatible semantics.

## Issue 2: Move GCS 308 Semantics Into GCS Endpoints

**Type:** AFK

**Blocked by:** Issue 1

**What to build**

Migrate GCS upload/check endpoints to declare `.success.adding(308)` and perform all GCS `308`, `Range`, empty-body, and completion interpretation inside custom endpoint decoders.

**Acceptance criteria**

- [ ] No production or test code references `.gcsResumableChunk`.
- [ ] GCS endpoints declare acceptable 308 through `AcceptableStatusCodes`.
- [ ] `308 + empty body + valid Range` returns incomplete/persisted offset.
- [ ] `308 + non-empty body` throws `NetworkError.invalidResponse`.
- [ ] `200/201 + completion body` returns complete.
- [ ] `4xx/5xx` uses generic failure mapping.

## Issue 3: Harden Request Preparation

**Type:** AFK

**Blocked by:** None - can start immediately

**What to build**

Fail fast when GET or DELETE requests use `NetworkTask.body`, add `NetworkError.invalidRequest(reason:)`, add client-wide `JSONEncoderFactory`, and cache the client-time formatter.

**Acceptance criteria**

- [ ] GET + `.body` throws `.invalidRequest`.
- [ ] DELETE + `.body` throws `.invalidRequest`.
- [ ] POST/PUT/PATCH + `.body` still build normally.
- [ ] `.plain`, `.uploadData`, and `.uploadFile` are unaffected.
- [ ] `JSONEncoderFactory` lives in its own file and is injected at `NetworkClient` construction.
- [ ] Default JSON encoding matches plain `JSONEncoder`.
- [ ] Injected snake_case encoder affects request body.
- [ ] `X-Client-Time` remains ISO8601 parseable and no longer creates a formatter per request.

## Issue 4: Seal Background Upload Session API

**Type:** AFK

**Blocked by:** None - can start immediately

**What to build**

Mark incomplete background upload session APIs unavailable so callers cannot accidentally rely on unsupported background transfer recovery.

**Acceptance criteria**

- [ ] `URLSessionNetworkSession.makeBackgroundUploadSession` is unavailable with an explanatory message.
- [ ] `MavioAPIClient.createBackgroundUploadSession` is unavailable with an explanatory message.
- [ ] No active production code calls the unavailable API.

## Issue 5: Add Focused Regression Tests

**Type:** AFK

**Blocked by:** Issues 1, 2, and 3

**What to build**

Add tests that lock behavior touched by this round: real `.uploadFile` paths, uploadFile failure mapping, and `refreshTokenIfNeeded()` public API branches.

**Acceptance criteria**

- [ ] Real `.uploadFile` progress uses file size.
- [ ] Missing upload file path does not crash progress reporting.
- [ ] External `.uploadFile` 401 maps to `.httpStatus`.
- [ ] `refreshTokenIfNeeded()` returns current valid token without refresh.
- [ ] `refreshTokenIfNeeded()` refreshes nearly expired token.
- [ ] `refreshTokenIfNeeded()` without provider throws unauthorized.
- [ ] Refresh failure propagates without calling `onRefreshFailed()`.

## Issue 6: Verify And Review Follow-up Hardening

**Type:** AFK

**Blocked by:** Issues 1-5

**What to build**

Run package and app verification, grep for removed symbols, and perform final subagent review.

**Acceptance criteria**

- [ ] Strict-concurrency package tests pass.
- [ ] Xcode app tests pass on iPhone 17 iOS 26.5 simulator.
- [ ] Removed symbols are absent: `gcsResumableChunk`, `isBodyOnlyDecoder`, `requiresHeaderAware`, old `progressQueue`, `Thread.sleep`.
- [ ] Background upload session appears only in unavailable declarations, if at all.
- [ ] Final review has no open P0/P1/P2 findings.

## Deferred Issue A: Refresh State Machine Refactor

**Type:** HITL

**Blocked by:** Follow-up hardening completion

**What to build**

Refactor refresh failure/retry/logout handling into an explicit state machine after this round stabilizes.

**Acceptance criteria**

- [ ] Behavior remains identical to current auth tests.
- [ ] No caller relies on `-> Never` control-flow initialization.
- [ ] New tests cover state transitions.

## Deferred Issue B: URLQueryEncoder And FormURLEncoder Matrix

**Type:** AFK

**Blocked by:** Follow-up hardening completion

**What to build**

Expand encoder test matrix without changing production behavior.

**Acceptance criteria**

- [ ] URLQueryEncoder negative/configuration cases are covered.
- [ ] FormURLEncoder escaping edge cases are covered.
- [ ] Existing behavior remains unchanged.

## Deferred Issue C: True Background Upload Support

**Type:** HITL

**Blocked by:** Product decision to support background uploads

**What to build**

Design and implement real background upload support with delegate handling, app relaunch reconnect, task persistence, identifier strategy, progress restoration, and completion delivery.

**Acceptance criteria**

- [ ] API is designed around background lifecycle constraints.
- [ ] Upload tasks survive app suspension/relaunch.
- [ ] Tests or integration harness cover delegate recovery paths.
> Superseded by `docs/superpowers/issues/2026-06-19-network-strict-remediation.md`. This file is retained for audit history only; do not treat unchecked items here as the current live backlog.
