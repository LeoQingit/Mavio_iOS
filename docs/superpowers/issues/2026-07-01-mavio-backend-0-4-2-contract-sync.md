# Mavio Backend 0.4.2 Contract Sync

Status: complete
Label: ready-for-agent

## Parent

2026-07-01 backend API contract sync.

## What to build

Synchronize the iOS and Android Mavio network SDK business API surface with backend contract `0.4.2`.

## Acceptance criteria

- [x] iOS and Android expose `CodePurpose.ResetPassword`.
- [x] iOS and Android expose `POST /users/password/reset`.
- [x] iOS and Android expose `GET /users/me/credits/today`.
- [x] iOS and Android expose `POST /users/me/invite/redeem`.
- [x] iOS and Android profile update payloads support the documented sparse profile fields.
- [x] iOS and Android `UserView` decode invite and athletic profile fields.
- [x] Focused backend API tests pass on both platforms.
- [x] Full network package tests pass on both platforms.

## Design

`docs/superpowers/specs/2026-07-01-mavio-backend-0-4-2-contract-sync-design.md`

## Plan

`docs/superpowers/plans/2026-07-01-mavio-backend-0-4-2-contract-sync.md`

## Blocked by

None.

## Completion notes

- Added the new backend SDK models, enum values, and endpoint factories on both platforms.
- Added mirrored iOS and Android backend API contract tests.
- Added safe real-backend lifecycle smoke coverage for `credits/today` and required invite metadata.
- Kept URL/path/baseURL input-defense behavior out of scope.

## Verification

- iOS focused: `swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests --quiet`
- iOS package: `swift test --package-path Packages/MavioNetwork --quiet`
- iOS app test build: `xcodebuild -project Mavio.xcodeproj -scheme Mavio -destination 'generic/platform=iOS Simulator' build-for-testing CODE_SIGNING_ALLOWED=NO`
- Android focused: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests 'com.mavio.network.MavioBackendApiTest' --rerun-tasks`
- Android package: `JAVA_HOME='/Applications/Android Studio.app/Contents/jbr/Contents/Home' PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --rerun-tasks`
