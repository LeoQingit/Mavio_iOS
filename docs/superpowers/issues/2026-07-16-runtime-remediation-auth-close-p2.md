# Runtime Remediation Phase 3: Auth And Close P2

Status: completed

Severity: P2

Spec: `docs/superpowers/specs/2026-07-16-runtime-remediation-batch-design.md`

## Problem

Verified auth and lifecycle edge cases can publish stale authority, complete a
drain early, lose a callback failure, retry after close, or report the wrong
public failure category.

## Required Behavior

- iOS cancelled login retirement keeps durable retirement but revokes the
  pending commit generation.
- iOS raw refresh-scope close is terminal for the coordinator/scope pair.
- Pre-existing caller cancellation wins before closed-client validation on
  public send and refresh entry.
- Android reentrant `NetworkClient.closeAndDrain()` does not publish global
  completion before owned auth drain finalization.
- Android reentrant coordinator close includes ordinary callback failure in the
  final drain result.
- Android loader retry rechecks global and scoped open state before every new
  attempt.
- An escaped current-flight context is trusted only while its exact flight is
  still registered and live.

## Acceptance

- Every interleaving is controlled by latches/hooks, not sleeps.
- Existing close-before/after-commit and fatal-dominance controls stay green.
- iOS and Android may implement independently but receive a final parity review.
- No callback/decode hard deadline or auth state-machine expansion is added.

## Resolution

- All listed iOS/Android cancellation, refresh scope, reentrant drain, callback
  failure, retry-after-close, and live-flight identity boundaries are covered
  by deterministic tests and reviewed commits.
- Android follow-up `fd88be4..cd8cdbd` additionally makes fatal waiter
  ownership settlement part of global/reentrant drain completion without
  changing ordinary callback or public API behavior.
- Final Android coordinator `110/110`, required `114/114`, full network `737`
  with one existing skip, and strict integrated gates passed.
