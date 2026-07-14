# Reject stale iOS inherited tasks after a session transition

Status: complete

## What to build

Prevent work created inside one request epoch from reacquiring the provider's current lease after its inherited lifetime closes. Fresh work without inherited epoch context remains admissible.

## Acceptance criteria

- [x] An A task resumed after B opens receives native cancellation before auth or transport.
- [x] Active nested and escaped tasks that already hold an A borrow remain cancellable by A retirement.
- [x] Fresh detached work without inherited context can acquire B normally.
- [x] No public API changes.

## TDD evidence

- RED: `testEscapedTaskCannotRebindToNextSessionAfterInheritedRequestFinishes` returned success, acquired a second lease, read B's token once, and sent one transport request.
- GREEN: the same public `NetworkClient.send` test receives `CancellationError`, with one A lease acquisition, zero B token reads, and zero stale transport requests; a fresh `Task.detached` then acquires B and succeeds.
- Focused: `swift test --filter NetworkRequestEpochLeaseTests` passed 22 tests.
- Full: `swift test` passed 599 tests with 0 failures.

## Blocked by

None.
