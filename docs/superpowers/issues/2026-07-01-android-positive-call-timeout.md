# Android Positive Call Timeout

Status: complete
Label: ready-for-agent

## Parent

2026-07-01 multi-agent network runtime parity review.

## What to build

Remove the Android `Duration.ZERO` call-timeout footgun by making all `NetworkSessionConfiguration` timeout values finite and strictly positive.

## Acceptance criteria

- [x] `NetworkSessionConfiguration(callTimeout = Duration.ZERO)` throws `IllegalArgumentException`.
- [x] Negative timeout values throw `IllegalArgumentException`.
- [x] Infinite timeout values throw `IllegalArgumentException`.
- [x] Over-OkHttp-limit finite timeout values throw `IllegalArgumentException`.
- [x] Default and upload timeout profiles remain finite and positive.
- [x] OkHttp client construction continues to apply configured positive timeouts.
- [x] Upload timeout profile overrides still apply to upload calls.
- [x] No iOS production code changes are made.

## Design

`docs/superpowers/specs/2026-07-01-android-positive-call-timeout-design.md`

## Blocked by

None - can start immediately.

## Completion notes

- `NetworkSessionConfiguration` now validates `connectTimeout`, `readTimeout`, `writeTimeout`, and `callTimeout` at construction.
- Valid timeout values must be finite, greater than `Duration.ZERO`, and no larger than `Int.MAX_VALUE` milliseconds.
- `OkHttpNetworkTransport` no longer preserves `Duration.ZERO` as an OkHttp no-timeout opt-out; conversion only handles already-valid positive durations and clamps positive sub-millisecond durations to `1 ms`.
- This is an intentional breaking tightening of the previous explicit no-timeout behavior.
- Android-only runtime change; iOS production code was not changed.

## Verification

- RED: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.session configuration rejects non positive and infinite timeouts'` failed before the over-OkHttp-limit guard because `(Int.MAX_VALUE + 1).milliseconds` was accepted.
- GREEN focused: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.OkHttpTransportTest.default session configuration bounds whole calls like iOS resource timeout' --tests 'com.mavio.network.OkHttpTransportTest.session configuration rejects non positive and infinite timeouts' --tests 'com.mavio.network.OkHttpTransportTest.default owned transport applies default finite whole call timeout to OkHttp client' --tests 'com.mavio.network.OkHttpTransportTest.configured call timeout bounds owned client requests' --tests 'com.mavio.network.OkHttpTransportTest.upload timeout profile overrides call timeout for upload calls' --tests 'com.mavio.network.OkHttpTransportTest.large file upload timeout profile overrides call timeout for file uploads'`
- GREEN regression: `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test`
