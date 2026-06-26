Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Make Android `OkHttpNetworkTransport.close()` deterministically complete suspended callers for registered, queued, and active calls. The transport should not depend on OkHttp callbacks after close, and it should not call `Call.enqueue(...)` while holding the lifecycle lock.

## Acceptance criteria

- [x] Closing after call registration but before enqueue completes the suspended caller and does not enqueue the call.
- [x] Closing queued or active calls completes suspended callers without hanging.
- [x] `Call.enqueue(...)` is outside the lifecycle critical section.
- [x] Injected/shared OkHttp clients are not shut down by borrowed transports.
- [x] Gradle tests cover the close paths.

## Completion notes

Implemented in the network runtime hardening work and re-verified during the runtime parity follow-up. The corresponding submodule commits and parent gitlinks are recorded in git history.

## Blocked by

None - can start immediately.
