# Retain Android inherited epoch work until completion

Status: complete

## What to build

Give every inherited network operation its own lifetime borrow and cancellation registration so replacing the coroutine Job cannot outlive the originating epoch unnoticed.

## Acceptance criteria

- [x] A detached child that starts an A POST remains registered until it completes.
- [x] Retiring A cancels the child's Job and transport before stale work can complete unnoticed.
- [x] Parent completion does not remove the underlying lease while child borrows remain.
- [x] Structured nested requests and fresh B requests retain existing behavior.

## Completion evidence

- Added a core-owned request epoch lifetime that registers every inherited operation Job and defers the underlying lease finish until all borrows drain.
- Added a final lease-active check at the borrow linearization point so retirement cannot admit stale refresh work before the retirement signal is delivered.
- Added public-path regressions for a detached `SupervisorJob` POST, structured nested send, retirement during inherited admission, and fresh A/B requests.
- `:mavio-network:test`: 552 tests, 1 environment skip, 0 failures.
- `:mavio-app-networking:test`: 199 tests, 0 failures.
- `:mavio-network:check :mavio-app-networking:check`: passed, including required-test and coverage gates.
- Two independent read-only reviews found no remaining P1/P2 in this phase.

## Blocked by

None.
