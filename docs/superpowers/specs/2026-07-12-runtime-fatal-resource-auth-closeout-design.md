# Runtime Fatal, Resource, and Auth Closeout Design

Status: approved

## Scope

Close four independently confirmed runtime defects without broadening public APIs or changing previously accepted retry and cancellation policies.

## Decisions

### Android transport fatal arbitration

When transport processing has already selected a JVM fatal, later managed or raw upload-progress failures cannot replace it. A progress cancellation may continue to replace an ordinary transport `IOException`; a distinct late fatal must retain exactly one caller or uncaught owner.

### Android upload snapshot ownership

The replay snapshot budget reservation and temporary directory acquire cleanup ownership immediately after creation. Every `Throwable` before guard publication releases both resources, then preserves the original fatal identity. Cleanup failure must not replace the primary fatal.

### Android decoder classification

A `CancellationException` from a public custom decoder is inspected for fatal causes and suppressed errors before it is classified as cancellation. The same nested fatal instance is rethrown. Plain cancellation behavior is unchanged.

### iOS proactive fallback terminal 401

An old-token proactive fallback followed by `503 -> 503 -> 401` reports terminal refresh failure exactly once even though the shared attempt budget prevents replay. It makes exactly three requests, performs no force refresh, and returns the same unauthorized error. The failure-report gate remains the exactly-once owner.

## Constraints

- No new public API.
- No additional transport or auth attempts.
- Preserve ordinary socket-failure versus progress-cancellation behavior.
- Preserve cancellation identity when no nested fatal exists.
- Preserve the accepted proactive-refresh amplification policy.
- Do not modify deferred URL defense, hard-deadline, JSON replay freezing, TLS pinning, error-body privacy, diagnostic-string privacy, or Gemini memory-cap policies.

## Verification

Each behavior starts with a deterministic failing test. Run focused tests after each fix, then the complete Android network module and iOS MavioNetwork package. Independent reviewers must check fatal dominance, exactly-once ownership, cleanup, and cross-platform auth semantics.
