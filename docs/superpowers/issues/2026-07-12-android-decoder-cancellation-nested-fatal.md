# Promote Nested JVM Fatals From Android Decoder Cancellation

Status: complete

## What to build

Apply the framework's fatal-first classification to cancellation exceptions thrown by public custom response decoders.

## Acceptance criteria

- [x] A fatal in the cancellation cause is rethrown by identity.
- [x] A fatal in the cancellation suppressed list is rethrown by identity.
- [x] The behavior holds through public `NetworkClient.send`.
- [x] Plain decoder cancellation remains cancellation.

## Blocked by

None - can start immediately.

## Verification

- RED: direct cause, direct suppressed, and public `NetworkClient.send` cases
  returned `CancellationException` instead of the nested fatal.
- GREEN: all three cases return the exact nested fatal instance; plain decoder
  cancellation remains unchanged.
- The complete Android network test run executed 594 tests at task completion
  with one existing skip and zero failures.
- Independent review approved recursive cycle-safe traversal, identity
  preservation through pipeline/client boundaries, and unchanged public API.
- Final closeout gate, after all follow-ups, executed 597 tests with one existing
  skip and zero failures.
