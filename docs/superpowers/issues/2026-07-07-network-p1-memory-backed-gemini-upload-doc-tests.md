Status: complete

## Parent

Plan: `docs/superpowers/plans/2026-07-07-network-p1-remediation.md`

## What to build

Document and test the approved policy that Gemini memory-backed upload overloads are small-payload APIs. Do not add a hard cap in this slice.

## Acceptance criteria

- [x] iOS source tests require the `Data` overload documentation to direct large uploads to the file-backed overload.
- [x] Android source tests require the `ByteArray` overload documentation to direct large uploads to the file-backed overload.
- [x] No global `NetworkTask.UploadData` limit is added.
- [x] No Gemini memory-backed hard cap is added in this batch.

## Verification

- `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectDataUploadOverloadDocumentsMemoryBackedSmallPayloadPolicy CODE_SIGNING_ALLOWED=NO` passed.
- `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home" ./gradlew --no-daemon --dependency-verification strict :mavio-app-networking:test --tests 'com.mavio.app.requests.GeminiUploadRequestsTest.direct data upload overload documents memory backed small payload policy'` passed.

## Blocked by

None - can start immediately.
