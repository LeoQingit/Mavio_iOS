# Android network logger failure isolation

Status: complete
Priority: P2

## What to build

Make injected observation logging non-authoritative. Ordinary logger exceptions must not replace a successful mutating response or bypass terminal 401 handling, while direct or wrapped JVM fatal errors remain fatal.

## Acceptance criteria

- [ ] A response logger exception cannot replace a successful POST result or trigger another transport attempt.
- [ ] A response logger exception on replayed terminal 401 cannot skip auth invalidation.
- [ ] All `NetworkEventRecorder` event types use one containment helper.
- [ ] Direct and wrapped JVM `Error` values still escape.
- [ ] Focused Android pipeline tests pass.

## Blocked by

None - can start immediately.

## Resolution

- Routed all five observation event kinds through one private recorder boundary.
- Ordinary logger exceptions are contained without affecting the request result.
- Direct and wrapped JVM fatal errors still escape.

## Verification

- Successful POST, replayed terminal 401 invalidation, and wrapped-fatal identity tests passed with forced recompilation.
- Independent task review found no issues.
