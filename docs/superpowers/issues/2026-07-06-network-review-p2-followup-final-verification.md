## Parent

Spec: `docs/superpowers/specs/2026-07-06-network-review-p2-followup-design.md`
Plan: `docs/superpowers/plans/2026-07-06-network-review-p2-followup.md`

## What to build

Status: complete
Label: complete

Run final verification and read-only review for the P2 follow-up batch.

## Acceptance criteria

- [x] iOS `MavioNetwork` package tests pass.
- [x] iOS `NetworkWiringTests` pass.
- [x] iOS network CI validator passes.
- [x] Android app-networking and network tests pass.
- [x] Android network CI validator passes.
- [x] Read-only review reports no unresolved P0/P1/P2 in the implemented scope.
- [x] Cross-repo pins resolve to the intended release-pair commits.

## Verification notes

- iOS `swift test --package-path Packages/MavioNetwork`: 459 tests passed.
- iOS `xcodebuild test -quiet -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests CODE_SIGNING_ALLOWED=NO`: passed.
- iOS `ruby Scripts/validate-network-ci-config.rb`: `network CI configuration ok`.
- Android `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test :mavio-network:test --rerun-tasks`: `BUILD SUCCESSFUL`.
- Android `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" bash Scripts/validate-network-ci-config.sh`: exit 0.
- Read-only agents reported no unresolved P0/P1/P2 after the final Gemini forwarded-init replay adjustment.
- Android runtime commits: `f713c2f9173d0e9ef652e8c8813279f905cebcc8`, `e2fac94da2d47c928201f27bc06ec4db3c4c089b`, `67dccb6b36f6a9608219579712b3f049a2f14fa9`.
- iOS runtime/API/docs commits: `87a8e00`, `da8c4b275e0dd93e0c3f04206acc2ec0dad55678`, `4c9c516f7cf029ccd125d7a7e957a19a7dcd126e`, `c1db05a86a64943200363f1ede41704337e438b3`, `d402e3b`.
- iOS pin commit: `c5dae75a46ee8ea0ea1131479a0ac9f55657ab7e`, pointing at Android `67dccb6b36f6a9608219579712b3f049a2f14fa9`.
- Android pin commit: `9d12208b2e41f1632359a9c0eb58a83c037c472a`, pointing at iOS `4c9c516f7cf029ccd125d7a7e957a19a7dcd126e`.

## Prerequisites

- `2026-07-06-p2-followup-android-gemini-forwarded-init-replay.md`
- `2026-07-06-p2-followup-cross-repo-pins.md`
- `2026-07-06-p2-followup-ios-usercore-visibility.md`
- `2026-07-06-p2-followup-docs-governance-cleanup.md`
