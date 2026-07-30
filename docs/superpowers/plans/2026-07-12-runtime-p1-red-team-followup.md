# Runtime P1 Red-Team Follow-up Plan

Status: complete

## Goal

Close the confirmed runtime findings from the 13-agent review without expanding into the explicitly deferred URL input, arbitrary hard-deadline, JSON replay freezing, diagnostic-string privacy, TLS policy, retained-error-body, or GitHub configuration work.

## Phase 1: Session epoch escape

- iOS: stale inherited TaskLocal context must never fall through to a newly opened session lease.
- Android: inherited work must hold a borrow and register its own Job until it finishes.

## Phase 2: Cancellation before side effects

- iOS: a cancelled refresh-failure waiter must not begin durable auth cleanup.
- Android: progress cancellation from a completed transport attempt must remain visible before any retry or replay.

## Phase 3: Exactly-once failure ownership

- iOS: the failure-report winner atomically owns the request epoch lease used by cleanup; report losers cannot overwrite it.

## Phase 4: P2 hardening

- iOS progress callback delivery is fenced against cancellation races.
- Android terminal fatal remains owned by the awaiting logical send.
- Android retains a bounded number of unobserved fatal refresh failures.
- iOS direct custom auth classifies native transient network failures without terminal invalidation.

## Phase 5: Human policy decisions

- Android executor saturation: hybrid terminal fallback selected; intermediate progress may fail open, while a successful request whose callback never started delivers terminal `1.0` exactly once outside transport execution.
- iOS close race: hybrid policy selected; admitted terminal unauthorized cleanup may
  cross close for the same generation, while close revokes every other cleanup write.

## Phase 6: Final-review progress ownership gaps

- Android failure cleanup preserves the original request error while reporting a
  distinct late managed-progress JVM fatal exactly once through the uncaught owner.
- Android terminal fallback remains available after earlier progress delivery when
  the mailbox is currently idle and the bounded executor is transiently saturated.
- iOS needs no mirrored mechanism: Swift progress callbacks are nonthrowing and its
  per-request serial callback queue has no bounded-executor rejection path.

## Method

Each AFK issue is implemented as one behavior test followed by the minimum production change. iOS and Android run concurrently only when their write scopes are independent. Every phase receives focused tests, full platform tests, and an independent read-only review.
