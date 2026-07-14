# Join Android Concurrent Close Finalization

Status: complete

## What to build

Make `closeAndDrain()` wait for and observe the same finalization outcome when another thread wins `close()` in the core client or app auth coordinator.

## Acceptance criteria

- A losing `closeAndDrain()` waits until first-close owned cleanup finishes.
- Cleanup failure is observed by all drain waiters with fatal dominance preserved.
- Owned resources close exactly once.
- Reentrant close/drain cannot self-deadlock.
- No new callback-quiescence guarantee is introduced.

## Verification

- Core deterministic winner/loser, cancellation, success, failure, fatal-dominance, and reentrant controls passed; final review was clean.
- App coordinator deterministic plain-close loser, active-commit fatal, exactly-once cleanup, and reentrant controls passed; final review was clean.
- The shared close and drain phases remain separate and private.
