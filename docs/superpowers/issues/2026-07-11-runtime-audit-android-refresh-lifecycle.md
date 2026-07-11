# Android Refresh Fatal And Pre-Start Lifecycle

Status: ready-for-agent
Type: AFK

## What to build

Preserve fatal JVM failures when cancellation races an entered commit, and immediately release a scoped lazy refresh flight cancelled before it starts.

## Acceptance criteria

- [ ] Fatal JVM errors take precedence over cancellation after commit has begun.
- [ ] Nonfatal commit failure retains the existing cancellation-first result.
- [ ] A never-started scoped flight is removed immediately and never runs its loader.
- [ ] Started flights continue to use the existing exactly-once completion cleanup.
- [ ] Repeated pre-start scope close does not grow retained-flight state.

## Blocked by

None - can start immediately.
