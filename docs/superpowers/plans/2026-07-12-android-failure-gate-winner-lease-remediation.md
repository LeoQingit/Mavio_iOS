# Android Failure-Gate Winner Lease Remediation Plan

**Goal:** Make the unique refresh-failure report winner retain its own request-epoch lease throughout terminal invalidation.

## Design

- Preserve the supported no-lease `markReportedIfNeeded()` API.
- Add an internal atomic claim operation that validates the request lease, binds it to the existing session generation, and claims report ownership under the gate lock.
- Route protected-request cleanup through that atomic operation instead of separate pre-bind and report calls.
- Once ownership is claimed, later waiters cannot mutate the winning lease.
- Preserve stale epoch/generation rejection and current no-gate/custom-auth behavior.

## TDD Tasks

- [x] Add deterministic same-flight two-waiter regressions where the winner pauses, the loser attempts to bind and finishes, and winner consumption must still succeed.
- [x] Record RED with the current replaceable single-lease slot.
- [x] Implement the internal atomic winner claim and block post-claim rebinding.
- [x] Run focused gate, pipeline, and app invalidation tests.
- [x] Run Android network and app-networking full check gates.
- [x] Obtain independent spec and concurrency review; update the issue to complete.

## Verification notes

- The network gate passed with the two pre-existing order-sensitive reentrant-close
  tests isolated; both isolated tests then passed in forced standalone runs.
- App-networking `check`, coverage verification, required tests, and critical
  coverage target verification passed.
- No repository build configuration was changed; the test isolation used a
  temporary Gradle init script under `/tmp`.
