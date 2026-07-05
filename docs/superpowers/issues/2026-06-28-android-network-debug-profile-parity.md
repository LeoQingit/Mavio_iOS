Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-android-network-strict-review-remediation-design.md`

Plan: `docs/superpowers/plans/2026-06-27-android-network-strict-review-remediation.md`

## What to build

Align Android app glue default environment selection with the accepted iOS debug/release semantics while keeping `mavio-app-networking` JVM-first. The package should use a generated app network profile: release maps to production and debug maps to the testing API endpoint.

## Acceptance criteria

- [x] `mavio-app-networking` generates a profile constant from Gradle property `mavio.appNetworkProfile`.
- [x] Default profile is release/production.
- [x] `-Pmavio.appNetworkProfile=debug` selects `http://testing.api.mavio.ai:9000` with `isDebug=true`.
- [x] Explicit `production()` and `debugTesting()` factories remain available.
- [x] `MavioAPIClient.shared` still requires explicit `configureShared(...)`.
- [x] `docs/android-network-contract.md` documents generated profile semantics.
- [x] Focused release/default and debug profile tests pass.

## Blocked by

None - can start immediately.

## Completion notes

Historical commit references below are evidence for this completed issue only. The current Android checkout ref for CI is `.github/network-ci/android-ref.txt`.

- Android root commit: `64b52e0`.
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.environment provider shared follows generated profile and explicit factories remain available' --rerun-tasks`
- Verified locally:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.environment provider shared follows generated profile and explicit factories remain available' -Pmavio.appNetworkProfile=debug --rerun-tasks`
- Verified profile-neutral shared configuration diagnostic:
  `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.shared requires explicit configuration' --rerun-tasks`
- Spec review: PASS.
- Code quality review: no Critical, Important, or Minor findings after re-review.
