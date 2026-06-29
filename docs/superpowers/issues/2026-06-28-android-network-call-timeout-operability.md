# Android Network Call Timeout Operability

Status: complete

## Parent

Review: 2026-06-28 Claude/Codex red-team network framework audit.

## What to build

Give Android network requests a bounded whole-call deadline that matches the production intent of the iOS request/resource timeout contract. The current Android defaults set connect/read/write timeouts, but leave OkHttp `callTimeout` at zero, allowing slow trickle responses or large uploads to occupy coroutines and connections indefinitely.

## Acceptance criteria

- [x] Android default session configuration has a finite whole-call timeout.
- [x] The chosen default is documented as the Android equivalent of the iOS request/resource timeout behavior, including any intentional difference.
- [x] Replay-safe GET/plain requests still classify non-cancellation call timeouts as transient request failures and retry according to the existing retry policy.
- [x] Non-replay-safe requests do not gain unsafe automatic transport replay because of the timeout change.
- [x] Focused tests prove a stalled call is bounded by the default configuration without relying on long wall-clock sleeps.

## Blocked by

- None - can start immediately

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.NetworkPipelineTest --tests com.mavio.network.OkHttpTransportTest
```

## Completion notes

- Android `NetworkSessionConfiguration.Default.callTimeout` now defaults to `60.seconds`, mirroring iOS `timeoutIntervalForResource`.
- Explicit `callTimeout = Duration.ZERO` remains an opt-out for OkHttp's no-call-timeout behavior.
- Added focused tests for the default configuration value and the owned OkHttp transport path that applies it.
- TDD red: the default configuration test failed while `callTimeout` was still zero.
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.NetworkPipelineTest --tests com.mavio.network.OkHttpTransportTest --rerun-tasks`
- Spec review: PASS.
- Code quality review: approved with no Critical, Important, or Minor findings.

## Follow-up completion notes: upload profiles

- Default Android calls remain bounded by the 60s whole-call timeout.
- Production upload endpoints now opt into finite upload profiles instead of relying on the 60s default:
  - GCS upload range/probe uses the 600s upload-optimized profile.
  - Gemini direct data/file upload uses the 3600s large-file upload profile.
- iOS uses the same profile names through `UploadOptions` and maps them to existing `SessionConfiguration` presets.
- Android uses the same profile names through `UploadOptions` and applies the selected profile to OkHttp call timeout for upload calls.
- Timeout durations are aligned, but connectivity behavior remains intentionally platform-native:
  - MavioNetwork's iOS `SessionConfiguration` presets use `timeoutIntervalForResource` on URLSession configurations with `waitsForConnectivity` enabled by default, so the resource budget can include time spent waiting for network connectivity.
  - Android uses OkHttp `callTimeout` with `retryOnConnectionFailure(false)` and does not add a URLSession-style connectivity wait layer. In weak-network cases Android may fail according to OkHttp connection/call timeout behavior where iOS may wait and later proceed within the same resource budget.
- URL/host/path/baseURL input-defense findings remain intentionally deferred.
