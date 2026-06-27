# Network Test System: Realtime Wait Cleanup

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Remove realtime sleeps and uncontrolled dispatchers from network unit tests before CI treats them as a reliable signal.

## Acceptance criteria

- [ ] `DispatchQueue.global().asyncAfter` in network XCTest code is replaced with deterministic synchronization.
- [ ] `usleep` in network XCTest code is removed.
- [ ] Android `Thread.sleep` in network JVM tests is removed.
- [ ] Android test use of `Dispatchers.Default` is replaced where it creates timing nondeterminism.
- [ ] Affected iOS filters pass three consecutive times.
- [ ] Affected Android filters pass three consecutive times.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
rg -n "sleep|usleep|asyncAfter|Dispatchers\\.Default|delay\\(" Packages/MavioNetwork/Tests /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/kotlin
for i in 1 2 3; do swift test --package-path Packages/MavioNetwork --filter NetworkPipeline; done
cd /Users/leoqin/Developer/Mavio/mavio_android
for i in 1 2 3; do ./gradlew :mavio-network:test --tests '*TokenRefreshCoordinatorTest*' --tests '*OkHttpTransportTest*'; done
```

## Blocked by

None - can start immediately.
