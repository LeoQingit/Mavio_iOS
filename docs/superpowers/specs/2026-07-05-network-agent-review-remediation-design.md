# Network Agent Review Remediation Design

## Goal

Close the July 5 multi-agent rereview findings for the dual-platform network framework, prioritizing production runtime parity and CI truthfulness before documentation and test-quality debt.

## Scope

In scope:

- Android stale token refresh protection.
- Android custom auth-session wrapper capability preservation.
- iOS terminal refresh-failure reporting after replayed 401 responses.
- Cross-repo pin and review-state documentation correctness.
- Logging/security diagnostic hardening that is not URL/host/path/baseURL input-defense.
- Cancellation-after-refresh semantics and brittle network test guardrails.

Out of scope:

- URL/host/path/baseURL input-defense issues already deferred by prior decision.
- New public retry/auth APIs unless required to preserve existing semantics.
- HITL GitHub admin setup for required checks or repository secrets; those remain human-owned blockers.

## Architecture

The fixes should keep existing public API shape and make the smallest behavior-preserving changes needed for iOS/Android parity:

- Token generation remains an app-layer session invariant. Token writes must advance generation so stale refresh commits can be rejected.
- Borrowed auth ownership must be orthogonal to auth capabilities. Wrappers may control close behavior, but must not hide optional interfaces used by the core pipeline.
- Retry/replay terminal reporting should be ordered so reporting semantics do not depend on remaining retry slots.
- CI pin files and review docs are source-of-truth records; they must match the commits being reviewed or explicitly state when a value is historical.
- Logging diagnostics should prefer coarse categories and numeric codes over caller-controlled strings.
- Test guardrails should verify observable behavior where possible and reserve source audits for narrow invariants that cannot be observed reliably.

## Phases

1. **Android Token Generation**
   Prevent stale refresh results from overwriting newer token writes by incrementing `sessionGeneration` on token update paths and correcting tests that currently encode the stale overwrite behavior.

2. **Android Custom Auth Wrapper**
   Preserve optional auth-session capabilities through `BorrowedCustomAuthSessionOwner` or replace it with wrappers that do not alter the delegate's auth interface.

3. **iOS Terminal 401 Reporting**
   Ensure a replayed terminal 401 reports refresh failure even when the shared retry budget is exhausted.

4. **Cross-Repo Pin And Review Docs**
   Update cross-repo pin files and stale final-verification docs, while documenting that human release-gate setup remains open.

5. **Security And Cancellation Mediums**
   Remove caller-controlled `NSError.domain` from diagnostics, align diagnostic schema where appropriate, and make direct Android refresh callers observe cancellation after commit.

6. **Test Quality Debt**
   Replace brittle source-string guardrails with behavior tests where practical, and loosen or remove fragile timing/source audits that do not add runtime confidence.

## Testing Strategy

Each phase uses TDD:

- Write one focused failing behavior test.
- Implement the smallest code change.
- Run the focused test and relevant existing regression tests.
- Request two read-only reviews: spec/parity compliance and code/test quality.
- Commit only after tests and reviews pass.

Final verification runs:

- iOS CI validator.
- Android CI, dependency-verification, wrapper, and fixture validators.
- Focused iOS/Android behavior tests touched by all phases.
- Diff checks in iOS root, iOS package, Android root, and Android network.
- Final multi-agent review for Critical/High regressions.

## Residual Risk

The two existing human-owned GitHub setup items remain outside code remediation. They should be documented truthfully, not marked as solved by code changes.
