# Network Post Review Remediation Design

## Goal

Close the actionable issues found by the latest multi-agent review while preserving the current network framework scope: runtime behavior parity, deterministic CI checks, and no new URL/host/path/baseURL input-defense work.

## Scope

Fix these items:

- iOS CI must not pin an Android commit that cannot be resolved.
- iOS CI configuration validation must catch an invalid Android pin when a sibling Android checkout exists.
- Android proactive refresh fallback must not mask a real terminal protected-endpoint 401 or skip auth cleanup.
- Android token refresh waiters must unregister under cancellation even when cancellation happens before the waiter reaches the result await block.
- iOS redirect contract fixture must prove blocked redirect bodies are not retained, using a redirect response body without reintroducing timing flake.
- Brittle tests should be replaced with behavior-oriented checks where the review identified concrete fragility.

Defer these items:

- Upload URL port validation parity and other URL/host/path/baseURL input-defense issues remain deferred by user direction.
- Public API naming/minimality P3 items remain backlog decisions because they are potentially breaking and not required for runtime parity.

## Architecture

Use the existing contract and local gate shape. CI pin validation remains source-controlled and local: if a sibling checkout exists, validate the configured SHA resolves in that checkout; if it is absent, skip with a warning so single-repo clones still work. Android runtime fixes stay inside existing auth/refresh internals and reuse existing public APIs. Test changes must assert observable behavior through existing transports, sessions, or Gradle-visible tasks instead of source-order string positions.

## Error Handling And Concurrency

Terminal protected-endpoint 401 remains the authoritative user-visible failure after a fallback token request reaches the backend. Proactive refresh failure remains logged as diagnostic context, but cleanup should run once through the existing auth failure gate. Token refresh waiter cancellation must remove the waiter before commit observation can proceed; commit may only begin when a live waiter actually observed the flight.

## Testing

Each fix is implemented with one red-green slice:

- Run validator against the current bad pin and observe failure after adding resolve validation, then update the pin and observe pass.
- Add Android network pipeline tests for fallback-token terminal 401 when proactive refresh failed with a network error.
- Add TokenRefreshCoordinator cancellation-window regression test using existing testing hooks or a narrowly scoped hook if needed.
- Adjust iOS redirect fixture so blocked redirect routes emit a body and tests still assert empty final body.
- Replace review-identified brittle tests with deterministic behavior checks or a narrower source audit that checks contract, not ordering.

## Review

After implementation, run targeted tests for each changed module and dispatch read-only subagents for spec compliance, runtime/concurrency review, parity review, and test-quality review.
