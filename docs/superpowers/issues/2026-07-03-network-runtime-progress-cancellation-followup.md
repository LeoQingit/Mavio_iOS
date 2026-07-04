Status: complete

## What to build

Harden upload progress terminal semantics so iOS queued terminal `1.0` is delivered after successful decode but suppressed if cancellation happens before the queued callback executes. Preserve Android cancellation when terminal progress observers throw `CancellationException`.

## Acceptance criteria

- [x] iOS has a regression test where queued terminal upload progress is cancelled before queue execution and does not emit `1.0`.
- [x] Existing iOS queued success tests still receive final `1.0` and release handlers after delivery.
- [x] Android has a regression test proving terminal progress observer `CancellationException` remains cancellation.
- [x] Focused iOS and Android progress tests pass.

## Blocked by

Complete.

## Completion notes

- iOS full package tests passed: `swift test --package-path Packages/MavioNetwork` (419 tests).
- Android network tests passed: `./gradlew :mavio-network:test --rerun-tasks`.
