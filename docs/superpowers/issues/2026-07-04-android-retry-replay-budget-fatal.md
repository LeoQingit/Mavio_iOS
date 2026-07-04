# Android Retry Replay Budget And Fatal Semantics

Status: ready-for-review

## What to build

Make Android retry and 401 replay use the same replay-safety and logical-budget constraints, and keep fatal JVM errors fatal in close and real-backend lifecycle paths.

## Acceptance criteria

- [x] Automatic retry uses `EndpointReplayRules.allowsReplay(endpoint)`.
- [x] 401 replay does not start when logical budget is exhausted.
- [x] Retry/replay OkHttp calls are clamped to remaining logical budget.
- [x] Fatal `Error` is primary when close aggregation encounters it.
- [x] Real-backend lifecycle `step` rethrows fatal `Error`.

## Blocked by

None - can start immediately.
