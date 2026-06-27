# iOS Nil-Expiry Session Token Parity

Status: open

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add iOS tests for auth/session behavior when token expiry is nil or unknown, matching Android coordinator expectations.

## Acceptance criteria

- [ ] Nil or unknown expiry does not accidentally treat an invalid token as indefinitely valid.
- [ ] Refresh behavior for nil expiry is explicit in tests.
- [ ] App coordinator and package coordinator behavior are both covered if they differ.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter TokenRefresh
```
