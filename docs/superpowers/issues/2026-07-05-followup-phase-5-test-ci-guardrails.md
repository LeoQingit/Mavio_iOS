Status: completed

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Strengthen targeted test and CI guardrails for runtime classes, response-body cancellation flake risk, iOS logger behavior, and real-backend workflow policy.

## Acceptance criteria

- [x] Android critical Jacoco includes cover runtime pipeline, auth coordinator, OkHttp transport, response collector, and upload progress body classes.
- [x] The Android response-body cancellation test is deterministic or explicitly guarded against flake regressions.
- [x] iOS logger sanitization has a behavior-level test, not only a source-string guard.
- [x] Real-backend workflow policy is documented as manual/release gate unless a separate decision approves automatic triggers.
- [x] Focused iOS and Android tests pass.

## Blocked by

None - can start immediately.

## Completion notes

- Android coverage gate now includes `EndpointPipeline`, `TokenRefreshCoordinator`, `OkHttpNetworkTransport`, `ResponseBodyCollector`, and `UploadProgressRequestBody`, with `GradleSmokeTest` guarding the include list.
- Android response-body cancellation coverage now uses direct `CompletableDeferred` synchronization under `runBlocking`; a source audit rejects sleep/delay and `Dispatchers.Default`/`withContext` regressions for that test.
- iOS `AppNetworkLogger` exposes an internal `formattedText(for:)` seam so `NetworkWiringTests` can assert sanitized behavior without touching OSLog internals.
- Real-backend testing docs now state that `.github/workflows/network-real-backend.yml` is a manual release gate and must not gain automatic triggers without a separate HITL decision.
- Verification:
  - `JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.GradleSmokeTest.module build script gates critical network coverage with jacoco' --tests 'com.mavio.network.NetworkPipelineTest.network close stress tests avoid real time timing primitives' --tests 'com.mavio.network.NetworkPipelineTest.response body collection cancellation test uses explicit synchronization' --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection'`
  - `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerFormatsSanitizedObservationTextWithoutRawSensitiveFields -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerUsesSanitizedObservationText`
  - `ruby Scripts/validate-network-ci-config.rb`
  - `git diff --check` in iOS and Android network worktrees.
- Subagent review:
  - Spec/parity reviewer: no findings.
  - Code quality reviewer: initial cancellation guard finding fixed; re-review resolved with no remaining findings.
