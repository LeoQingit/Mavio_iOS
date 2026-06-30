# Network Production Logging Default Noop

Status: complete

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, SEC-F01.

Spec: `docs/superpowers/specs/2026-06-30-network-production-logging-default-noop-design.md`

Plan: `docs/superpowers/plans/2026-06-30-network-production-logging-default-noop.md`

## What to build

Keep production network logging opt-in. Default framework and app wiring must not emit request metadata to stderr, OSLog, or other process logs unless a caller explicitly supplies a logger/sink.

## Acceptance criteria

- [x] Android `AppNetworkLogger()` does not write to `System.err` by default.
- [x] Android explicit `AppNetworkLogger(sink)` still emits sanitized event strings to the supplied sink.
- [x] Android app dependency factories continue to default to `NoopNetworkLogger`.
- [x] Source audit prevents `System.err.println` from returning as the default network logger sink.
- [x] iOS default app dependencies remain `NoopNetworkLogger`; explicit `AppNetworkLogger` remains opt-in.
- [x] Focused Android app-networking tests pass.

## Verification

- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test --tests 'com.mavio.app.networking.MavioAPIClientTest.app network logger*' --tests 'com.mavio.app.networking.MavioAPIClientTest.app dependencies default to noop network logger'`
- `JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home PATH="$JAVA_HOME/bin:$PATH" ./gradlew :mavio-app-networking:test`
- `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testDefaultAPIClientDependenciesUseAppWiringAndManagedSessionOwner -only-testing:MavioTests/NetworkWiringTests/testAPIClientDependenciesPreserveExplicitAppNetworkLogger CODE_SIGNING_ALLOWED=NO`

## Completion notes

- 2026-06-30 final verification:
  - Android focused `:mavio-app-networking:test` logger filters passed: `BUILD SUCCESSFUL`.
  - Android full `:mavio-app-networking:test` passed: `BUILD SUCCESSFUL`.
  - iOS focused `NetworkWiringTests` passed: `TEST SUCCEEDED`; both `testDefaultAPIClientDependenciesUseAppWiringAndManagedSessionOwner` and `testAPIClientDependenciesPreserveExplicitAppNetworkLogger` executed.
- The previously listed iOS default test name was stale; current equivalent is `testDefaultAPIClientDependenciesUseAppWiringAndManagedSessionOwner`.
- Source audit confirmed app-networking production sources no longer contain a default `System.err.println` logger sink.

## Blocked by

None.
