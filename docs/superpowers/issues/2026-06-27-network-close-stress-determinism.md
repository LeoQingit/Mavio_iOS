# Network Close Stress Determinism

Status: closed

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Harden close/cancel/stress tests so they rely on deterministic synchronization rather than scheduler timing.

## Acceptance criteria

- [x] iOS close/cancel stress tests use explicit gates or expectations.
- [x] Android close/cancel stress tests avoid timing sleeps and uncontrolled dispatcher races where possible.
- [x] Affected tests pass multiple consecutive runs.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
for i in 1 2 3; do swift test --package-path Packages/MavioNetwork --filter Close; done
cd /Users/leoqin/Developer/Mavio/mavio_android
for i in 1 2 3; do ./gradlew :mavio-network:test --tests '*Close*'; done
```

## Resolution

Closed on 2026-06-29.

- iOS: added a source audit and replaced timing-based close/cancel waits in `NetworkPipelineTests.swift` with expectations, lock-protected state, and cancellation continuations.
- Android: added a source audit and replaced close/cancel sleeps, timed request waits, `Dispatchers.Default` races, and weak cancellation assertions with explicit MockWebServer gates, same-dispatcher probes, and real OkHttp `Call.isCanceled()` observation.

Verified with:

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
for i in 1 2 3; do swift test --package-path Packages/MavioNetwork --filter 'Close|Cancel|Cancellation'; done

cd /Users/leoqin/Developer/Mavio/mavio_android
for i in 1 2 3; do JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' ./gradlew :mavio-network:test --tests '*close*' --rerun-tasks; done
```

Note: Gradle `--tests '*Close*'` is case-sensitive and did not select the lowercase `close` tests locally, so the final verification used `*close*`.
