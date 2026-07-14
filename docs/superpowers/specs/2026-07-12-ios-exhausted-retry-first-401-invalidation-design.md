# iOS Exhausted-Retry First-401 Invalidation Design

## Goal

Align iOS with Android when a refreshable, replay-safe request receives its
first 401 only after the shared retry budget is exhausted: return terminal
unauthorized and report refresh failure exactly once without adding an attempt
or starting a refresh.

## Current Failure

For `503 -> 503 -> 401`, the third response arrives with
`transportAttempt == 3` and `hasRetriedAfterRefresh == false`.
`canStartRetryAttempt` correctly rejects another attempt, but
`shouldNotifyTerminalRefreshFailure` currently requires
`hasRetriedAfterRefresh == true`, so terminal invalidation is skipped.

## Decision

Extend the existing private terminal-notification predicate with a defaulted
boolean reason, named `retryBudgetExhaustedBeforeFirstUnauthorized`.

The predicate may report when either:

1. a refresh replay already occurred and the replayed request returned 401; or
2. the first 401 cannot start auth replay because the shared retry budget is
   exhausted.

All existing requirements remain mandatory: an auth session exists, the status
is 401, the destination is Mavio refreshable auth, and endpoint replay rules
allow replay.

Only the early `canStartRetryAttempt == false` unauthorized branch passes the
new reason as true, and only when `hasRetriedAfterRefresh == false`. An old-token
fallback after proactive refresh failure still reports through that failure's
existing exactly-once gate. Requiring `proactiveRefresh.failure == nil` does not
fully match Android because it suppresses reporting for this fallback path.
Both the fixed three-attempt ceiling and an exhausted remaining resource
deadline are shared-budget exhaustion and receive the same terminal behavior.

## Preserved Behavior

- Exactly three requests are sent for `503 -> 503 -> 401`.
- All three requests use the old token.
- No `forceRefresh` policy call occurs.
- Replay-safety rules are unchanged.
- The returned error remains `NetworkError.unauthorized` with the same body.
- Existing replayed-401 notification still reports exactly once.
- Proactive refresh failure keeps its old-token fallback and existing report
  gate; exhausted-budget terminal 401 claims that gate without a force refresh.

## Tests

Extend `testAuthReplayDoesNotStartAfterRetryBudgetIsExhausted` to assert:

- three requests;
- two retry sleeps;
- three `reuseIfValid` policy calls and no `forceRefresh`;
- three `Bearer old-token` authorization headers;
- terminal unauthorized remains unchanged; and
- `handleRefreshFailureCount == 1`.

The new count assertion must fail on the current implementation before any
production change. Retain the existing replayed-401 exact-once test as a
regression against duplicate notification.

Add a proactive-refresh-failure variant that asserts the same request, sleep,
policy, token, and unauthorized behavior while reporting exactly once through
the proactive failure gate.

## Non-Goals

- No additional request or auth replay.
- No retry-budget or deadline redesign.
- No public API change.
- No Android production change.
- No changes to excluded URL/host/path/baseURL defenses or callback hard-wall
  policy.
