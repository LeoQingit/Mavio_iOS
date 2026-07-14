# Clean Android refresh waiter cancelled during flight entry

Status: complete
Priority: P2

## What to build

Make refresh-flight waiter ownership exactly-once when cancellation occurs while `value` is acquiring its initial mutex. The cancelled waiter must not keep a flight alive, admit an observerless commit, or suppress an unobserved fatal failure.

## Acceptance criteria

- [x] Cancellation during the initial contended flight mutex removes the registered waiter.
- [x] When all real waiters cancel before commit, the refresh task cannot commit.
- [x] A fatal failure with no live waiter remains observable by drain.
- [x] Existing cancellation-after-commit semantics remain unchanged.
- [x] Focused and full Android network tests pass.

## Blocked by

None functionally; execute after `2026-07-13-android-refresh-commit-target-identity.md` to avoid overlapping edits.

## Resolution

The initial flight-mutex acquisition now lives inside the existing cancellation cleanup boundary. Deterministic contended-entry tests prove exact waiter removal, no observerless commit, and fatal identity through drain. The focused regressions passed 2/2, required network tests passed 39/39, and independent specification and quality reviews approved the final tests and implementation.
