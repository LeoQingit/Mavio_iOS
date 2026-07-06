Status: complete
Label: complete

## What to build

Replace the review-identified brittle tests with deterministic behavior-oriented checks.

## Acceptance criteria

- [x] Android redirect body test no longer relies on throttled timing and a one-second timeout.
- [x] App networking cleanup/stale-commit tests assert behavior rather than source statement ordering where practical.
- [x] Gradle coverage gate test verifies actual task availability or wiring, not only build-script substrings.

## Verification

- `./gradlew :mavio-network:test :mavio-app-networking:test --rerun-tasks`.

## Blocked by

None - can start immediately.
