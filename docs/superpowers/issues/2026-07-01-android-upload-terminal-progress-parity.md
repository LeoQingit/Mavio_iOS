# Android Upload Terminal Progress Parity

Status: complete
Label: ready-for-agent

## Parent

2026-07-01 multi-agent network runtime parity review.

## What to build

Make Android upload terminal progress match iOS endpoint-success semantics. Exact upload progress `1.0` must be emitted only after the upload endpoint send succeeds through acceptable status handling, response body limit enforcement, and response decoding.

## Acceptance criteria

- [x] Android successful upload endpoint sends emit exact terminal progress `1.0`.
- [x] Android upload decoder failures do not emit exact terminal progress `1.0`.
- [x] Android transport upload progress no longer emits exact `1.0` before pipeline success.
- [x] Existing Android upload cancellation, response failure, redirect, and write failure progress guarantees remain covered.
- [x] iOS behavior is not changed.
- [x] Focused Android progress tests and full `:mavio-network:test` pass.

## Design

`docs/superpowers/specs/2026-07-01-android-upload-terminal-progress-parity-design.md`

## Blocked by

None - can start immediately.

## Completion notes

- Android terminal upload progress now belongs to `EndpointPipeline`: exact `1.0` is emitted after acceptable response handling, body-limit enforcement, successful response decoding, and a final cancellation check.
- Android transport upload progress now emits intermediate byte progress only; `OkHttpNetworkTransport` no longer emits exact `1.0` when response collection completes.
- Added Android behavior tests for successful upload terminal progress, decoder failure with no terminal progress, and cancellation after decoder return with no terminal progress.
- Updated Android transport tests so transport success, response failure, cancellation, and write/flush failure paths do not emit exact `1.0`.
- Spec compliance review: approved after scoped diff review.
- Code quality review: approved after adding the decode-after cancellation check.

Verification:

- Focused Android progress tests passed:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.upload data emits terminal progress only after decoder succeeds' --tests 'com.mavio.network.NetworkPipelineTest.upload data decoder failure does not emit terminal progress' --tests 'com.mavio.network.NetworkPipelineTest.upload data cancellation after decoder returns prevents terminal progress' --tests 'com.mavio.network.OkHttpTransportTest.upload data sends exact body and reports monotonic intermediate progress below one' --tests 'com.mavio.network.OkHttpTransportTest.transport upload completion does not emit terminal progress after response completion'`
- Full Android network tests passed:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test`
