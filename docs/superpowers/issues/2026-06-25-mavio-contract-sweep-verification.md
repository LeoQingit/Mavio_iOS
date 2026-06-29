Status: closed

# Mavio Contract Sweep Verification

## What to build

Sweep the codebase for stale old backend contract references and run final verification for the package SDK adaptation. The slice is complete when old refresh paths, old headers, and old device-info property names are gone from production code, and the targeted package/App test suites pass.

## Acceptance criteria

- [x] Search finds no production references to old Mavio headers, old device-info fields, the old refresh path, or `TokenRefreshEndpoint`.
- [x] Package tests pass with `swift test --package-path Packages/MavioNetwork`.
- [x] App network wiring tests pass with `xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests`.
- [x] Optional manual smoke checks reach `http://testing.api.mavio.ai:9000/users/me` and `http://testing.api.mavio.ai:9000/sessions/current/refresh` and return HTTP 401 without transport failure.
- [x] Final diff review shows only intentional adaptation changes plus any explicitly reported pre-existing package changes.

## Blocked by

- docs/superpowers/issues/2026-06-25-mavio-package-sdk-endpoint-contract.md
- docs/superpowers/issues/2026-06-25-mavio-documented-header-contract.md
- docs/superpowers/issues/2026-06-25-mavio-app-jwt-refresh-wiring.md

## Resolution

Closed 2026-06-29 after final contract sweep verification.

Production-code searches found no old `TokenRefreshEndpoint`, old refresh path variants, old Mavio client headers, or old device-info field names in `Mavio` and `Packages/MavioNetwork/Sources`. Remaining production matches are the documented app/platform fields, documented headers, and `/sessions/current/refresh`.

Verification:

```bash
rg -n "TokenRefreshEndpoint|/auth/refresh|/refresh-token|/token/refresh|X-Device|X-Device-|X-Platform|X-App-Version|deviceId|device_id|deviceName|device_name|platformName|platform_name|Authorization-Token|Auth-Token" Mavio Packages/MavioNetwork/Sources -g '*.swift'
rg -n "appCode|appVersion|appPlatform|appPlatformVersion|x-app-code|x-app-version|x-app-platform|x-app-platform-version|sessions/current/refresh|refreshToken" Mavio Packages/MavioNetwork/Sources -g '*.swift'
swift test --package-path Packages/MavioNetwork
xcodebuild test -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests -quiet
curl -i --max-time 15 http://testing.api.mavio.ai:9000/users/me
curl -i --max-time 15 -X POST http://testing.api.mavio.ai:9000/sessions/current/refresh
```

Results:

- Package: 387 tests, 0 failures.
- App `NetworkWiringTests`: passed on iPhone 17 simulator, iOS 26.5.
- `/users/me`: HTTP 401 without transport failure.
- `POST /sessions/current/refresh`: HTTP 401 without transport failure. A GET probe returned HTTP 405 with `allow: POST`, which confirms the route exists and requires the documented method.
