# iOS Exhausted Retry Budget Skips First-401 Invalidation

Status: complete

## Severity

P2 cross-platform auth parity defect.

## Problem

For a refreshable replay-safe request with responses `503 -> 503 -> 401`, the
third attempt exhausts the transport retry budget. iOS correctly refuses another
replay, but terminal failure notification also requires
`hasRetriedAfterRefresh == true`. Because this is the first 401, notification is
skipped and the stale session is not invalidated.

Android explicitly performs terminal invalidation for the same sequence.

## Impact

- iOS retains the rejected token/session and does not enter login-required state.
- The same backend behavior produces different auth lifecycle outcomes across
  platforms.

## Required behavior

- A first 401 that cannot replay solely because the shared attempt budget is
  exhausted must still execute terminal refresh-failure notification.
- Preserve the accepted strategy that an old-token first 401 at exhausted budget
  is terminal.
- Do not add attempts or change replay-safety rules.

## TDD target

Extend the existing iOS `503 -> 503 -> 401` test to assert exactly one failure
notification, three requests carrying the old token, no refresh replay, and the
same terminal unauthorized error. Keep the existing Android test as parity proof.

## Evidence

- Independently confirmed by pipeline review and a dedicated cross-platform
  validator.
- iOS decision points: `EndpointPipeline.swift` around lines 358 and 843.
- Android reference behavior: `EndpointPipeline.kt` around line 446.

## Resolution

- The private terminal-notification predicate now accepts an explicit
  first-401 retry-budget-exhaustion reason, defaulting to false.
- Only the early unauthorized retry-budget guard supplies that reason before a
  refresh replay; proactive fallback reports through its existing failure gate.
- Existing auth-session, 401, refreshable-destination, and replay-safety gates
  remain mandatory.

## Verification

- The existing `503 -> 503 -> 401` test first failed with refresh-failure count
  `0 != 1`.
- After the fix it reports exactly once while retaining three old-token
  requests, two sleeps, no `forceRefresh`, and terminal unauthorized.
- The neighboring replayed-401 exact-once regression passes.
- The complete MavioNetwork package passed 621 tests at the original resolution.
- Independent review found no P1/P2/P3 issue.

## Reopened follow-up

The completed fix covered `503 -> 503 -> 401` only when proactive refresh had no failure. With an old-token proactive fallback on each attempt, the early exhausted-budget guard still skips terminal reporting because it requires `proactiveRefresh.failure == nil`.

Additional acceptance criteria:

- [x] Proactive fallback followed by `503 -> 503 -> 401` reports exactly once.
- [x] The request count remains three, retry sleeps remain two, and force refresh remains unused.
- [x] All attempts continue to carry the admitted old token.
- [x] The same terminal unauthorized error remains caller-visible.

The exhausted-budget first-401 reason no longer excludes proactive fallback.
It claims the fallback's existing exactly-once failure gate and does not add a
request, retry sleep, or force-refresh call.

### Follow-up verification

- RED: `swift test --filter NetworkPipelineTests/testProactiveFallbackUnauthorizedReportsWhenRetryBudgetIsExhausted` executed one test and failed only at the report assertion with `0` instead of `1`.
- GREEN: the same command executed one test with zero failures.
- Focused controls: one filtered `swift test` run executed 10 tests with zero failures, covering direct fallback-401, plain exhausted `503/503/401`, replayed-401 exact-once, and cancellation behavior.

## Review remediation

- [x] The proactive fixture now throws the recognized transient refresh error `NetworkError.requestFailed(URLError(.timedOut))`.
- [x] The fixture retains all generated proactive failure gates and the contextual terminal handler records the gate it receives.
- [x] The regression asserts one contextual report and object identity with the third, terminal attempt's exact gate while retaining all request, token, sleep, policy, no-force-refresh, and terminal-error assertions.
- [x] The covering single test passed with 1 test and 0 failures.
- [x] The focused auth controls passed with 10 tests and 0 failures.

Exact commands and outputs are appended under `Review remediation` in
`.superpowers/sdd/2026-07-12-task-4-report.md`. No further production correction
was required. The pre-existing URLSession deprecation warnings remain an
out-of-scope P3.

## Final-review cancellation follow-up

- [x] A public `NetworkClient.send` regression exhausts the shared attempt
  budget with proactive fallback and suspends inside the contextual terminal
  failure handler.
- [x] Cancelling the send while that handler is suspended reports exactly once
  and throws `CancellationError` after the handler is released.
- [x] The auth fixture does not provide a request epoch lease, proving task
  cancellation is checked directly after terminal reporting.
- [x] The fix is the missing post-await `Task.checkCancellation()` in
  `reportTerminalRefreshFailureIfNeeded`; no retry or public API was added.

RED surfaced the terminal unauthorized error after cancellation. GREEN passed
the new regression, and the focused Task 4 auth controls passed 11 tests with
zero failures. Full command evidence is appended to
`.superpowers/sdd/2026-07-12-task-4-report.md`.

Final fresh package verification passed 623 tests with zero failures. Independent
re-review approved cancellation precedence, exactly-once reporting, no epoch
dependency, and no added retry or public API.
