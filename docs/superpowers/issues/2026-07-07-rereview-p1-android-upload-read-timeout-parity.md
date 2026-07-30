Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-rereview-remediation.md`

## What to build

Align Android upload timeout profiles with iOS by applying extended `readTimeout` values for upload calls.

## Acceptance criteria

- [x] `UploadOptimized` applies 120s read and write timeout with 600s call timeout.
- [x] `LargeFileUploadOptimized` applies 300s read and write timeout with 3600s call timeout.
- [x] Default non-upload requests keep the existing default timeout behavior.
- [x] Tests inspect effective OkHttp timeout values without real-time sleeps.

## Verification

- RED: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.*upload*timeout*'` failed before implementation with 3 timeout assertion failures.
- GREEN: same command passed after adding upload read timeout configuration and applying it in `OkHttpNetworkTransport.newCall`.
- GREEN: `standard upload and non upload calls keep client timeouts` verifies Standard upload and plain requests retain client read/write/call timeouts.
- GREEN: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest'` passed.

## Blocked by

None - can start immediately.
