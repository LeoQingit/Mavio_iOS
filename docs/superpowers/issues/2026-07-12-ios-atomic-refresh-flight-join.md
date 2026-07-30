# Make iOS refresh-flight join atomic

Status: complete

## What to build

Ensure a refresh caller either registers on an accepting flight or retries against a replacement flight without observing a spurious cancellation from the acceptance transition.

## Acceptance criteria

- [x] Acceptance and waiter registration cannot be separated by an actor reentrancy window.
- [x] A live caller racing a non-accepting flight joins or creates the replacement flight.
- [x] Caller cancellation and close semantics remain exactly once.

## Blocked by

None - can start immediately.
