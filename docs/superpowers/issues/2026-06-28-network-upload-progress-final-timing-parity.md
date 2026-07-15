# Network Upload Progress Final Timing Parity

Status: complete

## Parent

Review: 2026-06-28 Claude/Codex red-team network framework audit.

## What to build

Align Android upload progress final-completion semantics with iOS. Upload progress should not report the terminal `1.0` merely because the request body was written to the socket; it should report final completion only after the transport has collected a successful response and cancellation has not won.

## Acceptance criteria

- [x] Android upload progress does not emit final `1.0` when the request body writes successfully but the response fails.
- [x] Android upload progress does not emit final `1.0` when cancellation wins after body write and before response completion.
- [x] Android successful upload still emits monotonic progress and a terminal `1.0`.
- [x] iOS and Android behavior is documented or covered by shared contract language for final upload progress timing.
- [x] Tests avoid arbitrary sleeps and use deterministic response/cancellation synchronization.

## Blocked by

- None - can start immediately

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_android
./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest --tests com.mavio.network.NetworkPipelineTest
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Upload
```

## Completion notes

- Moved Android upload terminal progress emission out of request-body `writeTo` and into successful response collection in `OkHttpNetworkTransport`.
- Added deterministic Android tests for response failure after body write, cancellation after body write before response completion, and the race where terminal progress callback attempts cancellation after success has already won.
- Documented the Android/iOS upload progress final-timing contract in `docs/android-network-contract.md`.
- TDD evidence: worker reported the cancellation race test failed when `finish()` ran before successful continuation completion, then passed after success won first.
- Reviews: spec re-review passed all acceptance criteria; code red-team review found no blocking issues and only noted a P3 dependency-upgrade risk from `InternalCoroutinesApi`.
- Verified on 2026-06-28:
  - `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.OkHttpTransportTest --tests com.mavio.network.NetworkPipelineTest --rerun-tasks`
  - `swift test --package-path Packages/MavioNetwork --filter Upload`
- Fourth-round iOS follow-up on 2026-06-29:
  - Regular iOS upload byte/fraction progress is capped at `Double(1.0).nextDown`; exact terminal `1.0` is reserved for `UploadProgressReporter.finish()` after successful response collection.
  - Added reporter tests for over-complete, exact-byte-complete, and non-finite intermediate reports.
  - Subagent review found a P3 non-finite-value regression in the first cap implementation; fixed by preserving the finite guard before the intermediate cap.
  - Replaced fragile iOS URLSession upload source-string probes with behavior coverage:
    - `testURLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress`
    - `testURLSessionUploadCancellationAfterResponseBodyBeforeCompletionDoesNotEmitFinalProgress`
  - Scope note: the iOS source-probe replacement covers cancellation behavior only. HTTP status failures after URLSession has successfully collected a response are evaluated later by the endpoint pipeline and are not part of this iOS cancellation contract.
  - Verified:
    - `swift test --package-path Packages/MavioNetwork --filter UploadProgressReporter`
    - `swift test --package-path Packages/MavioNetwork --filter NetworkPipelineTests/testURLSessionUploadWithProgress`
    - `swift test --package-path Packages/MavioNetwork --filter Upload`
    - `swift test --package-path Packages/MavioNetwork`
