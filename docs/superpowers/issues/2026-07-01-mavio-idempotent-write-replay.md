# Mavio Idempotent Write Replay

Status: complete
Label: ready-for-agent

## Parent

2026-07-01 backend API contract sync.

## What to build

Mark every currently exposed Mavio non-GET endpoint factory as explicitly replay-safe and eligible for transient/status retry on iOS and Android.

## Acceptance criteria

- [x] iOS scoped non-GET Mavio endpoint factories use `.replaySafe`.
- [x] iOS scoped non-GET Mavio endpoint factories use `.retryTransientFailures`.
- [x] Android scoped non-GET Mavio endpoint factories use `EndpointReplayPolicy.ReplaySafe`.
- [x] Android scoped non-GET Mavio endpoint factories use `EndpointTransportRetryPolicy.RetryTransientFailures`.
- [x] GET endpoints keep automatic behavior.
- [x] No global retry defaults, idempotency headers, or URL/path input defenses are changed.
- [x] Focused and full network package tests pass on both platforms.

## Design

`docs/superpowers/specs/2026-07-01-mavio-idempotent-write-replay-design.md`

## Plan

`docs/superpowers/plans/2026-07-01-mavio-idempotent-write-replay.md`

## Blocked by

None.

## Completion notes

- Added mirrored policy assertions to the iOS and Android backend API contract tests.
- Applied explicit replay/retry opt-ins at endpoint factory boundaries only.
- Removed a transient iOS session-id path validation test/change from this batch because URL/path input-defense work remains deferred.

## Verification

- iOS focused: `swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests --quiet`
- iOS package: `swift test --package-path Packages/MavioNetwork --quiet`
- Android focused: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.MavioBackendApiTest' --rerun-tasks`
- Android package: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --rerun-tasks`
