Status: ready-for-agent

# Mavio Contract Sweep Verification

## What to build

Sweep the codebase for stale old backend contract references and run final verification for the package SDK adaptation. The slice is complete when old refresh paths, old headers, and old device-info property names are gone from production code, and the targeted package/App test suites pass.

## Acceptance criteria

- [ ] Search finds no production references to old Mavio headers, old device-info fields, the old refresh path, or `TokenRefreshEndpoint`.
- [ ] Package tests pass with `swift test --package-path Packages/MavioNetwork`.
- [ ] App network wiring tests pass with `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests`.
- [ ] Optional manual smoke checks reach `http://testing.api.mavio.ai:9000/users/me` and `http://testing.api.mavio.ai:9000/sessions/current/refresh` and return HTTP 401 without transport failure.
- [ ] Final diff review shows only intentional adaptation changes plus any explicitly reported pre-existing package changes.

## Blocked by

- docs/superpowers/issues/2026-06-25-mavio-package-sdk-endpoint-contract.md
- docs/superpowers/issues/2026-06-25-mavio-documented-header-contract.md
- docs/superpowers/issues/2026-06-25-mavio-app-jwt-refresh-wiring.md
