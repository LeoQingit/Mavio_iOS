# Network Test System: Risk Follow-Up Issues

Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Publish explicit follow-up issues for known risks that are intentionally outside the first CI/fixture hardening phase.

## Acceptance criteria

- [x] Issue exists for iOS upload URL port validation parity.
- [x] Issue exists for iOS nil-expiry session/token parity.
- [x] Issue exists for retry idempotency shared fixture coverage.
- [x] Issue exists for decoder/error mapping shared fixture coverage.
- [x] Issue exists for close/stress determinism.
- [x] Issue exists for coverage thresholds after baseline artifacts exist.
- [x] Issue exists for Android CI cross-repo checkout/secrets if unresolved by the GitHub Actions slice.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
rg -n "upload URL port|nil-expiry|retry idempotency|decoder/error|close/stress|coverage thresholds|cross-repo" docs/superpowers/issues
```

## Blocked by

None - can start immediately.

## Completion notes

Created follow-up issues for upload URL port parity, nil-expiry token parity, retry idempotency fixtures, decoder/error mapping fixtures, close/stress determinism, coverage baseline thresholds, and Android CI cross-repo checkout/secrets.
