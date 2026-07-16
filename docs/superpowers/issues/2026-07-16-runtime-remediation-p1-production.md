# Runtime Remediation Phase 1: P1 Production

Status: ready-for-agent

Severity: P1

Spec: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`

## Problem

Three verified runtime boundaries can violate production ownership or auth
state:

1. Android scope retirement is stored on a scope value shared by multiple
   coordinators, allowing one coordinator to retire and complete another lane.
2. OkHttp can publish a pre-callback throwable to the Mavio caller and then
   rethrow the same throwable uncaught on the Dispatcher thread.
3. Login commit lacks a named caller-cancellation admission checkpoint, so
   cancellation before token-store admission can still mutate auth state.

## Required Behavior

- Scope terminality belongs to the exact `(coordinator, scope)` pair.
- A pre-callback throwable has exactly one owner. Mavio preserves fatal and
  cancellation identity for the caller without a second uncaught copy.
- Login commit cancellation before store-write admission revokes the exact
  pending authorization and writes no token.
- After store-write admission, token mutation and bookkeeping are durable,
  non-cancellable, and exactly once.
- No public API is added or widened.

## Acceptance

- Deterministic RED tests reproduce all three defects before production edits.
- Android cross-coordinator same-scope reuse remains supported.
- Borrowed OkHttp resources remain borrowed.
- iOS and Android login tests cover cancellation before and after admission.
- Focused suites and required-test registries pass.
- Independent task review reports spec compliance and code quality clean.

