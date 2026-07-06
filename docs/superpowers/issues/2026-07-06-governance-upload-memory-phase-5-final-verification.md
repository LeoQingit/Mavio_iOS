## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-governance-and-upload-memory-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-governance-and-upload-memory.md`

## What to build

Status: complete

Refresh cross-repo pins after substantive commits, run final gates, dispatch read-only review agents, and record final verification evidence.

## Acceptance criteria

- [x] iOS `.github/network-ci/android-ref.txt` points at the latest substantive Android commit.
- [x] Android `.github/network-ci/ios-ref.txt` points at the latest substantive iOS commit.
- [x] iOS validator and NetworkWiringTests pass.
- [x] Android `mavio-network` and `mavio-app-networking` tests pass.
- [x] Android network CI validator passes.
- [x] Read-only review reports no unresolved P0/P1/P2 in the implemented scope.
- [x] Final verification notes include commit SHAs, pin targets, gate output, and review summaries.

## Blocked by

- `2026-07-06-governance-upload-memory-phase-1-docs-validator.md`
- `2026-07-06-governance-upload-memory-phase-4-gemini-memory-backed-docs.md`

## Verification notes

- iOS substantive commit: `6563431c60dfc7e731a8d31c620503494cb9e7c8`.
- iOS pin-only commit: `66a09b3`.
- Android substantive commit: `10b1925c3b9a3179d6cdf5d86e580ff5e218a69c`.
- Android pin-only commit: `e58449a`.
- Android network submodule commit: `221b9ef5a5d88cbae868b9eb903d2ee4aa435ca5`.
- iOS `.github/network-ci/android-ref.txt`: `10b1925c3b9a3179d6cdf5d86e580ff5e218a69c`.
- Android `.github/network-ci/ios-ref.txt`: `6563431c60dfc7e731a8d31c620503494cb9e7c8`.
- `ruby Scripts/validate-network-ci-config.rb` passed in iOS.
- `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" sh Scripts/validate-network-ci-config.sh` passed in Android.
- Android targeted gate passed: `./gradlew :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest' :mavio-network:test --tests 'com.mavio.network.EndpointContractTest' --tests 'com.mavio.network.ByteArraySemanticsTest' --tests 'com.mavio.network.SourceContractAuditTest.upload data transport path does not call public copying getter' --tests 'com.mavio.network.OkHttpTransportTest.upload data sends constructor snapshot when caller mutates source bytes'`.
- iOS targeted gate passed: `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectDataUploadOverloadDocumentsMemoryBackedSmallPayloadPolicy CODE_SIGNING_ALLOWED=NO`.
- Read-only review agents reported no code or pin P0/P1/P2 in the implemented scope after metadata cleanup. Governance review initially flagged phase metadata and verification notes as P1/P2; this issue records the cleanup.
