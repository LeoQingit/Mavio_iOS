# Stop pre-cancelled iOS requests before auth and transport admission

Status: complete
Priority: P2

## What to build

Install caller cancellation ownership before opening the epoch child start latch. An already-cancelled public request must complete with native cancellation and perform zero auth preparation and zero transport work.

## Acceptance criteria

- [x] A pre-cancelled request using an epoch-providing auth session never invokes auth preparation or transport.
- [x] Cancellation releases the start latch so no child task remains suspended.
- [x] Epoch retirement and nested request behavior remain unchanged.
- [x] Success, ordinary failure, fatal identity, and committed terminal progress retain current precedence.
- [x] Focused and full iOS network tests pass.

## Blocked by

None - can start immediately.

## Resolution

Caller cancellation ownership is installed before latch admission. The deterministic regression reports native cancellation with zero auth and transport calls, `NetworkRequestEpochLeaseTests` passed 38/38, and the exact regression identifier is registered in the fail-closed package test manifest and validator mirror. Independent batch review approved the final behavior and guard coverage.
