# Android Cancelled Call Can Enter OkHttp Dispatcher

Status: complete

## Severity

P2 runtime transport resource-pressure defect.

## Problem

`OkHttpNetworkTransport` checks completion before entering the enqueue transition
section, but does not check it again immediately before `call.enqueue`. Caller
cancellation can claim completion, remove the call from the transport registry,
and cancel it after the first check; the enqueue path can then submit that already
cancelled call to OkHttp.

## Impact

- Cancelled calls can enter `readyAsyncCalls` or briefly occupy
  `runningAsyncCalls` and per-host slots.
- Cancel storms can delay live traffic and leave calls outside the transport's
  active-call registry while queued in OkHttp.
- OkHttp does not send the cancelled request, so this is P2 resource pressure,
  not a duplicate-request or data-integrity P1.

## Required behavior

- Cancellation and enqueue must share a final linearization check.
- A call whose completion owner is cancellation must never enter OkHttp's
  dispatcher.
- Preserve close/enqueue serialization and exactly-once continuation behavior.

## TDD target

Pause after the current completion check but before `call.enqueue`, cancel the
request, release the pause, and assert the real OkHttp dispatcher has zero added
ready/running calls and the transport registry is empty.

## Evidence

- Independently confirmed by transport review and an OkHttp 4.12 source-level
  validator.
- Production location: `OkHttpNetworkTransport.kt` around lines 149-185.

## Resolution

- The final completion check and `Call.enqueue` now execute atomically under
  the existing per-attempt `completionLock` used by all completion claims.
- `Call.enqueue` remains inside `enqueueTransitionLock`, preserving
  close/enqueue serialization.
- Cancellation-first unregisters without enqueue; enqueue-first still permits
  cancellation to call `Call.cancel()`.
- No second completion state or public API was added.

## Verification

- A real OkHttp Dispatcher RED proved the old implementation set
  `RealCall.isExecuted` after cancellation had already won.
- Cancellation-first now leaves `isExecuted` false, dispatcher counts zero,
  and the active registry empty.
- Enqueue-first still cancels the executed call and drains the dispatcher.
- Seven focused enqueue/close/cancellation regressions pass.
- The full network test/check gate passes with the known order-sensitive
  reentrant-close test isolated; that isolated test also passes standalone.
- Independent review found no production P1/P2/P3 issue after the test executor
  cleanup P2 was fixed.

### Reproducible split-gate evidence

The temporary `/tmp/mavio-exclude-reentrant-close.gradle` contained:

```groovy
allprojects {
    tasks.withType(Test).configureEach {
        filter {
            excludeTestsMatching(
                'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain waits for skipped current flight before reporting other drain failure'
            )
        }
    }
}
```

The remaining complete suite and checks were forced to execute with:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew -I /tmp/mavio-exclude-reentrant-close.gradle \
  :mavio-network:test :mavio-network:check --rerun-tasks
```

Result: `BUILD SUCCESSFUL in 11s`, 11 actionable tasks, all executed.

The isolated test was forced standalone with:

```bash
JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' \
./gradlew :mavio-network:test \
  --tests 'com.mavio.network.TokenRefreshCoordinatorTest.reentrant close and drain waits for skipped current flight before reporting other drain failure' \
  --rerun-tasks
```

Result: `BUILD SUCCESSFUL in 4s`, 8 actionable tasks, all executed.
