Status: completed

## Parent

Spec: `docs/superpowers/specs/2026-07-05-network-rereview-followup-hardening-design.md`
Plan: `docs/superpowers/plans/2026-07-05-network-rereview-followup-hardening.md`

## What to build

Run final validators, focused changed-area tests, diff checks, and multi-agent read-only review after phases 1-5 complete.

## Acceptance criteria

- [x] iOS and Android CI validators pass.
- [x] Android dependency verification validators pass.
- [x] Fixture mirror validator passes.
- [x] Focused iOS and Android changed-area tests pass.
- [x] Final multi-agent review reports no Critical/High unresolved issues.

## Blocked by

- `2026-07-05-followup-phase-1-docs-tls-state.md`
- `2026-07-05-followup-phase-2-ios-raw-bytes-cancel.md`
- `2026-07-05-followup-phase-3-gemini-upload-snapshot.md`
- `2026-07-05-followup-phase-4-android-retry-budget.md`
- `2026-07-05-followup-phase-5-test-ci-guardrails.md`

## Completion notes

Verified refs at final review time:

- iOS root: `a9cde5c605782cc75c5344cd9993005f4bc39eb0`
- iOS `Packages/MavioNetwork`: `c04a5c8db8a82a889cd297a354e96b68c2f22adc`
- Android root: `bfaee851b6be0de6e3f3bec38f0d39eb794d0764`
- Android `mavio-network`: `e388c03584faad03c5ed605a3f9f91a126c20fb5`

Verification commands run:

- `ruby Scripts/validate-network-ci-config.rb`
- `bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-ci-config.sh`
- `bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-wrapper.sh`
- `bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification.sh`
- `bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-gradle-dependency-verification-tests.sh`
- `bash /Users/leoqin/Developer/Mavio/mavio_android/Scripts/validate-network-contract-fixture-mirror.sh`
- `swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests/testRawURLSessionDataResponseCancelsTaskBeforeLocalBodyLimitEarlyExits --filter NetworkPipelineTests/testRawURLSessionDiagnosticCappedDataContinuesScanningAfterRetainedCapUntilBackendSummaryComplete`
- `swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter NetworkPipelineTests/testHTTPStatusRetryDoesNotSleepWhenDelayConsumesRemainingResourceBudget --filter NetworkPipelineTests/testHTTPStatusRetryDoesNotSleepPastRemainingResourceBudget`
- `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectDataUploadThrowingFactoryRejectsPollutedURLsAndBuildsFinalizeHeaders -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadThrowingFactoryUsesUploadFileTask`
- `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerFormatsSanitizedObservationTextWithoutRawSensitiveFields -only-testing:MavioTests/NetworkWiringTests/testAppNetworkLoggerUsesSanitizedObservationText`
- `JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest' :mavio-network:test --tests 'com.mavio.network.NetworkPipelineTest.HTTP status retry policy rejects delay equal to remaining logical budget' --tests 'com.mavio.network.NetworkPipelineTest.Retry-After exceeding remaining logical budget fails without sleeping' --tests 'com.mavio.network.NetworkPipelineTest.transient transport retry policy fails without sleeping when delay exceeds remaining logical budget' --tests 'com.mavio.network.NetworkPipelineTest.retry delays must leave positive logical budget before sleeping'`
- `JAVA_HOME=/opt/homebrew/Cellar/openjdk@17/17.0.19/libexec/openjdk.jdk/Contents/Home ./gradlew --no-daemon --dependency-verification strict :mavio-network:test --tests 'com.mavio.network.GradleSmokeTest.module build script gates critical network coverage with jacoco' --tests 'com.mavio.network.NetworkPipelineTest.network close stress tests avoid real time timing primitives' --tests 'com.mavio.network.NetworkPipelineTest.response body collection cancellation test uses explicit synchronization' --tests 'com.mavio.network.OkHttpTransportTest.canceling during response body collection stops collection'`
- `git diff --check` in iOS root, iOS package, Android root, and Android network.

Multi-agent review:

- Runtime/parity reviewer found one Medium: iOS allowed retry delay equal to remaining budget while Android rejected equality. Fixed in iOS package commit `c04a5c8` and pinned by iOS root commit `a9cde5c`; re-review reported no findings.
- CI/test guardrail reviewer reported no findings and no Critical/High.
- Concurrency/lifecycle reviewer reported no Critical/High; residual Low: a separate Android test-only `runBlocking` gate can hang on assertion failure if its cleanup gate is not released.
- Logging/security reviewer reported no Critical/High; residual Low: free-form direct `NetworkObservationEvent` message/diagnostic text normalizes URLs/control characters but does not classify arbitrary bare secrets such as `Bearer_secret-token`.

No unresolved Critical or High issues remain in the reviewed scope. URL/host/path/baseURL input-defense findings remain intentionally deferred by the parent decision.
