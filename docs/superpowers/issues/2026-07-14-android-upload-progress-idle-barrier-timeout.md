# Android upload progress idle barrier timeout

Status: complete
Priority: P2

## What to build

Bound the test-only upload progress executor idle barrier so a blocked callback or failed test cannot hang a direct Gradle test process indefinitely.

## Acceptance criteria

- [ ] The test-only barrier accepts a bounded timeout with a 5-second default.
- [ ] All waits and stability checks consume one monotonic deadline.
- [ ] Timeout throws `AssertionError` with accepted, completed, outstanding, active-thread, and pool-size diagnostics.
- [ ] A deterministic regression blocks counted work, observes the timeout, releases in `finally`, and then proves normal idle succeeds.
- [ ] No watchdog thread or additional executor is introduced.

## Blocked by

None - can start immediately.

## Resolution

- Added a 5-second default to the internal test barrier.
- One monotonic deadline now bounds counted-work waits and stability checks.
- Timeout diagnostics include accepted, completed, outstanding, active, and pool state.

## Verification

- RED failed because the timeout API did not exist.
- The timeout/recovery regression and nine adjacent saturation/drain tests passed with forced execution.
- Independent task review found no issues.
