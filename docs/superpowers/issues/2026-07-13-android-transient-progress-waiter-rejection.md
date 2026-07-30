# Recover One Transient Android Progress Waiter Rejection

Status: complete

## What to build

Prevent a one-shot `RejectedExecutionException` while dispatching an upload-progress waiter from stranding a public send.

## Acceptance criteria

- One transient rejection is recovered by a bounded internal path.
- The send completes and progress ordering remains valid.
- Persistent rejection does not spin or retry without bound.
- Fatal and cancellation ownership remain unchanged.

## Verification

- RED: public send remained suspended after a one-shot waiter dispatch rejection.
- GREEN: one bounded `completeResume` fallback recovered the rejected publication.
- Focused public-send, ordering, cancellation, and fatal-ownership controls passed.
- Permanently rejecting dispatchers remain an explicitly accepted out-of-scope configuration; no unbounded retry was added.
