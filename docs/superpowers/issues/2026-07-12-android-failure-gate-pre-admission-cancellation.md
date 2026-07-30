# Android Failure-Gate Winner Can Cancel Before Cleanup Admission

Status: complete

## Severity

P2 runtime auth lifecycle defect.

## Problem

The unique failure-report winner claims the shared gate before app cleanup owns
the session-transition path. If the caller is cancelled while waiting for
`sessionTransitionMutex` or the UserCore snapshot, the gate remains reported but
no cleanup is admitted. Other waiters from the same refresh flight cannot take
over.

## Impact

- The current terminal invalidation can be lost.
- The stale session can remain installed and `loginRequired` can remain false.
- A later independent refresh flight can recover, so this is not a permanent
  authentication deadlock and is classified P2 rather than P1.

## Required behavior

- Once failure-report ownership is claimed, cleanup admission must either become
  durable or ownership must be safely transferable.
- Preserve caller cancellation as the request result.
- Preserve epoch/generation fencing so an old winner cannot clear a replacement
  account.
- Match the existing post-admission `NonCancellable` cleanup semantics without
  making the whole refresh state machine heavier.

## TDD target

Pause another transition owner, let a terminal request claim the gate and block
before pending-clear admission, cancel that request, then prove the current
session still reaches the existing login-required cleanup exactly once without
allowing stale cross-epoch writes.

## Evidence

- Independently confirmed by three auth/runtime review agents.
- Claim: `mavio-network/.../AuthSession.kt` and
  `TokenRefreshCoordinator.kt::claimReportIfNeeded`.
- Cancellable admission wait: `mavio-app-networking/.../AppAuthSessionCoordinator.kt`
  around the session-transition mutex and snapshot stages.

## Resolution

- The gate claim now performs both lease checks before ownership is recorded and
  cannot throw a new lease cancellation after `hasReported` becomes true.
- The built-in app coordinator uses an explicit `durableAdmission` path only
  for a non-null claimed gate and the captured-epoch callback.
- Gate-null and missing-current-token cleanup retain their legacy cancellable
  admission behavior.
- Durable cleanup re-observes the original caller cancellation after cleanup,
  while existing epoch/generation fences prevent stale cross-account writes.

## Verification

- RED proved a claimed winner cancelled before mutex admission left the expired
  token installed.
- RED proved broad non-null shielding incorrectly changed missing-token cleanup.
- RED proved nullable contextual cleanup incorrectly shielded a null gate.
- New exact-once, replacement-login, missing-token, and null-gate regressions
  pass with the existing auth lifecycle tests.
- `:mavio-network:test`, `:mavio-network:check`,
  `:mavio-app-networking:test`, and `:mavio-app-networking:check` pass together.
- Independent task review and two re-reviews found no remaining P1/P2/P3 issue.
