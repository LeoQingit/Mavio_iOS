# Network App Logger Production Default

Status: complete

## Parent

Review: 2026-06-30 Claude/Codex dual-platform network framework audit, SEC-F01.

Spec: `docs/superpowers/specs/2026-06-30-network-app-logger-production-default-design.md`

Plan: `docs/superpowers/plans/2026-06-30-network-app-logger-production-default.md`

## What to build

Make app-level network client assembly silent by default in production-style dependencies while keeping explicit logger injection available for debugging and tests.

## Acceptance criteria

- [x] iOS app `MavioAPIClient.Dependencies()` defaults to `NoopNetworkLogger`.
- [x] iOS explicit `AppNetworkLogger` injection still reaches produced clients and refresh clients.
- [x] Android app `MavioAPIClient.Dependencies.production/static/placeholderForTesting` default to `NoopNetworkLogger`.
- [x] Android explicit `AppNetworkLogger` injection still reaches produced clients and auth refresh client assembly.
- [x] Core package defaults remain unchanged and continue to default to `NoopNetworkLogger`.
- [x] Focused iOS and Android tests pass.

## Blocked by

None - can start immediately.

## Verification

- RED iOS: `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testDefaultAPIClientDependenciesUseAppWiringAndManagedSessionOwner -only-testing:MavioTests/NetworkWiringTests/testAPIClientDependenciesPreserveExplicitAppNetworkLogger` failed on the default logger assertion before implementation.
- GREEN iOS focused: same command passed after changing the default logger.
- GREEN iOS regression: `xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests` passed.
- RED Android: `./gradlew :mavio-app-networking:test --tests com.mavio.app.networking.MavioAPIClientTest` failed on `app dependencies default to noop network logger` before implementation.
- GREEN Android focused: same command passed after changing app dependency defaults.
- GREEN Android regression: `./gradlew :mavio-app-networking:test` passed.

## Completion notes

- iOS core `MavioNetwork.NetworkClient` default logger was already `NoopNetworkLogger`; only app `MavioAPIClient.Dependencies` default changed.
- Android core `NetworkClient` default logger was already `NoopNetworkLogger`; only app `MavioAPIClient.Dependencies` factory defaults changed.
- Explicit `AppNetworkLogger` injection remains available on both platforms.
