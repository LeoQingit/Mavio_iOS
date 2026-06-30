# Android Gradle Module Allprojects Cleanup

Status: complete

## Parent

Review: 2026-06-29 Claude fourth-round follow-up, P3 Gradle cleanup.

## What to build

Remove the duplicate `allprojects` block from Android `mavio-network/build.gradle.kts`. The Android root build owns shared aggregate-project policy, and the standalone `mavio-network` build should keep dependency locking at project scope rather than redeclaring root-level `allprojects` configuration.

## Decision

User selected Option A: fix now, keep the root Gradle policy, preserve standalone module dependency locking, and add a small regression test.

## Acceptance criteria

- [x] `mavio-network/build.gradle.kts` no longer declares its own `allprojects` block.
- [x] Root `/Users/leoqin/Developer/Mavio/mavio_android/build.gradle.kts` remains the owner of aggregate-build shared policy.
- [x] Standalone `mavio-network` builds keep project-level `dependencyLocking.lockAllConfigurations()`.
- [x] A Gradle smoke test fails if the module build script reintroduces `allprojects` or drops standalone dependency locking.
- [x] Android module, standalone wrapper, and root Gradle tests pass.
- [x] Existing unrelated Android root `settings.gradle.kts` changes are not touched or staged.

## Verification

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-network:test --tests 'com.mavio.network.GradleSmokeTest.module build script does not duplicate root allprojects configuration'
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon :mavio-network:test
JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew --no-daemon test
```

Standalone wrapper check from `/Users/leoqin/Developer/Mavio/mavio_android/mavio-network` now passes after `mavio-real-backend-test-support` resolves the network project path according to the active Gradle layout:

- Android root layout: use `:mavio-network`.
- Standalone `mavio-network` layout: use root project `:`.

## Completion notes

- Added a test-first guard to `GradleSmokeTest`; it failed before removing the duplicate module block, then failed again when dependency locking was missing, and passed after converting the block to project scope.
- Replaced the module-level `allprojects { dependencyLocking { lockAllConfigurations() } }` block with top-level `dependencyLocking { lockAllConfigurations() }`.
- The root Android build still applies `dependencyLocking.lockAllConfigurations()` through its own `allprojects` policy.
- The sibling real-backend test-support module now works in both root and standalone layouts.
