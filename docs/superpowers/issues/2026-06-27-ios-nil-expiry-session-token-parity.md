# iOS Nil-Expiry Session Token Parity

Status: closed

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add iOS tests for auth/session behavior when token expiry is nil or unknown, matching Android coordinator expectations.

## Acceptance criteria

- [x] Nil or unknown expiry does not accidentally treat an invalid token as indefinitely valid.
- [x] Refresh behavior for nil expiry is explicit in tests.
- [x] App coordinator and package coordinator behavior are both covered if they differ.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter TokenRefresh
```

## Resolution

Closed on 2026-06-29.

- App behavior already treats `Token.expiresAt == nil` as refresh-required, and `NetworkWiringTests.testAppAuthSessionCoordinatorRefreshesTokenWithUnknownExpiry` covers refresh and commit.
- Package behavior is callback-based rather than `Date?`-based. Added explicit package coverage that maps unknown expiry to `isAccessTokenNearlyExpired == true` and verifies `.reuseIfValid` refreshes and commits instead of reusing the current token.

Verified with:

```bash
swift test --package-path Packages/MavioNetwork --filter 'CoordinatedAuthSessionTests|TokenRefresh'
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:MavioTests/NetworkWiringTests/testAppAuthSessionCoordinatorRefreshesTokenWithUnknownExpiry CODE_SIGNING_ALLOWED=NO
```
