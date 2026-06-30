Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-30-auth-refresh-precommit-discard-design.md`

Plan: `docs/superpowers/plans/2026-06-30-auth-refresh-precommit-discard.md`

## What to build

Run focused cross-platform verification after all implementation slices land and confirm no cap fallback or unrelated staged files remain.

## Acceptance criteria

- [x] iOS focused package tests pass.
- [x] Available iOS app auth tests pass or the exact environment limitation is recorded.
- [x] Android network focused tests pass.
- [x] Android app networking focused tests pass.
- [x] `rg` finds no `maxStagedLoadedSessionCount`, `MaxStagedLoadedSessionCount`, or `purgeStagedLoadedSessionsIfNeeded` in production or relevant tests.

## Blocked by

- `2026-06-30-auth-refresh-precommit-discard-ios-network.md`
- `2026-06-30-auth-refresh-precommit-discard-ios-app.md`
- `2026-06-30-auth-refresh-precommit-discard-android-network.md`
- `2026-06-30-auth-refresh-precommit-discard-android-app.md`

## Completion

- `swift test --package-path /Users/leoqin/Developer/Mavio/mavio_ios/Packages/MavioNetwork --filter TokenRefreshCoordinatorTests`: 22 tests, 0 failures.
- `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests`: `** TEST SUCCEEDED **`. `xcrun simctl list devices available | rg "iPhone 16"` returned no available iPhone 16 simulator.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-network:test --tests com.mavio.network.TokenRefreshCoordinatorTest --rerun-tasks`: `BUILD SUCCESSFUL`.
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.AppAuthSessionCoordinatorTest --rerun-tasks`: `BUILD SUCCESSFUL`.
- `rg -n "maxStagedLoadedSessionCount|MaxStagedLoadedSessionCount|purgeStagedLoadedSessionsIfNeeded|staged refresh sessions are capped|BoundsAbandonedStagedRefreshes" ...`: no matches.
