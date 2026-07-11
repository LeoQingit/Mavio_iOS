# Runtime Audit Remediation Implementation Plan

Date: 2026-07-11

## Method

Each phase is a tracer bullet. Add one behavior test, prove it RED against the current implementation, make the smallest production change that turns it GREEN, then continue. Run focused tests after every cycle and the full dual-platform gates after all phases.

## Phase 1: Epoch Provenance And Delivery

- RED: a request nested from client A into client B must not inherit A's lease; retiring B must cancel B's request.
- GREEN: carry provider identity with the ambient epoch context and inherit only on identity match.
- RED: iOS retirement after a child task finishes but before its parent resumes must suppress success and ordinary error delivery.
- GREEN: perform a parent-side lease check after every child await used by `send` and `refreshTokenIfNeeded`.

## Phase 2: App Auth Transition Arbitration

- RED: cancelling a queued iOS auth transition must not retire the current session.
- GREEN: make transition waiter registration cancellation-aware and check cancellation before retirement/handoff.
- RED: begin-login followed by close must reject the pending commit on both platforms.
- GREEN: validate lifecycle, pending epoch, and epoch-open at the UserCore write boundary.
- RED: a newer login that wins before invalidation notification dispatch must suppress the old notification.
- GREEN: carry source epoch/generation through final dispatch arbitration.
- RED: a superseded iOS login commit must return `false` and leave the newer pending commit intact.
- GREEN: revalidate authority after the UserCore await.

## Phase 3: Refresh Lifecycle

- RED: Android cancellation after commit start must not hide a fatal JVM `Error`.
- GREEN: give fatal completion precedence while retaining cancellation precedence for nonfatal failures.
- RED: repeatedly closing a scope between flight registration and lazy start must not grow retired flights or start the loader.
- GREEN: immediately remove never-started flights; started flights retain existing completion cleanup.

## Phase 4: Terminal Progress

- RED: cancellation or epoch retirement before the completion gate must return cancellation without `1.0`.
- GREEN: move terminal progress behind one success/cancellation commit point.
- RED: cancellation initiated by a terminal observer after success commits must not retroactively turn the result into cancellation.
- GREEN: do not perform cancellation/epoch checks after committed terminal notification.

## Phase 5: Deadline, Snapshot, And Timeout

- RED: cancellation immediately after iOS snapshot budget reservation must not consume future capacity.
- GREEN: establish lexical reservation cleanup before the first throwing operation.
- RED: iOS snapshot/proactive-refresh elapsed time must reduce the first transport timeout and prevent transport after exhaustion.
- GREEN: use one request-entry monotonic deadline for every attempt.
- RED: Android replay-safe upload with no reachable retry/401 replay path must not create a file snapshot.
- GREEN: use the same reachable-replay predicate as iOS.
- RED: a huge finite iOS timeout must not trap.
- GREEN: use saturating millisecond conversion.

## Phase 6: Byte Ownership

- RED: Android production response collection and raw decoding must preserve array identity internally while public construction/getters remain defensive.
- GREEN: add owned factories/internal accessors and transfer raw response ownership.
- RED: ordinary Android body preparation must not call copying getters or copy framework-owned arrays at each layer.
- GREEN: copy once in `RequestBody.Data`, then transfer through `PreparedRequest` to OkHttp.
- RED: ordinary iOS `Data` mutation after endpoint construction must not alter uploaded bytes.
- GREEN: retain Data COW and document that externally aliased `bytesNoCopy` storage must remain immutable.

## Phase 7: Cancellation And Close Surface

- RED: one- and multi-level `NSUnderlyingErrorKey` cancellation must classify as cancellation without looping on malformed chains.
- GREEN: add bounded, cycle-safe traversal.
- RED: completed authorized commit IDs from epoch retirement must not accumulate, while close-authorized completion remains usable once.
- GREEN: retain only close completions and consume IDs on successful allowance.
- RED: ordinary iOS API consumers must be able to close a `CoordinatedAuthSession` scope without closing an injected shared coordinator.
- GREEN: expose the existing scoped, idempotent `close()` outside SPI.

## Verification

- Focused Swift and Gradle tests per tracer bullet.
- Full MavioNetwork Swift test suite, including TSan where supported.
- Full Android `mavio-network` and `mavio-app-networking` unit suites.
- Existing dual-platform contract/fixture gates.
- Independent multi-agent code review of every accepted finding and its regression test.
- Verify excluded policies and files remain unchanged.
