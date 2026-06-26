Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Make Android `OkHttpNetworkTransport.close()` deterministically complete suspended callers for registered, queued, and active calls. The transport should not depend on OkHttp callbacks after close, and it should not call `Call.enqueue(...)` while holding the lifecycle lock.

## Acceptance criteria

- [ ] Closing after call registration but before enqueue completes the suspended caller and does not enqueue the call.
- [ ] Closing queued or active calls completes suspended callers without hanging.
- [ ] `Call.enqueue(...)` is outside the lifecycle critical section.
- [ ] Injected/shared OkHttp clients are not shut down by borrowed transports.
- [ ] Gradle tests cover the close paths.

## Blocked by

None - can start immediately.
