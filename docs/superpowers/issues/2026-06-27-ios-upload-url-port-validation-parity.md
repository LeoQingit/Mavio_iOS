# iOS Upload URL Port Validation Parity

Status: deferred-by-user-url-input-defense

## Parent

Spec: `docs/superpowers/specs/2026-06-27-network-test-system-hardening-design.md`

Plan: `docs/superpowers/plans/2026-06-27-network-test-system-hardening.md`

## What to build

Add iOS tests that prove upload URL validators reject invalid or unsafe explicit ports with parity to Android external destination validation.

## Scope note

2026-06-29 update: Maintainer explicitly deferred URL/host/path/baseURL input-defense runtime changes while prioritizing framework runtime behavior and iOS/Android network alignment work. Upload URL port validation remains tracked here, but implementation is intentionally skipped in the current batch.

## Acceptance criteria

- [ ] iOS upload URL validator rejects ports above `65535`.
- [ ] iOS upload URL validator rejects malformed port text.
- [ ] Tests cover GCS and Gemini upload URL validator entry points if both exist.
- [ ] Behavior is documented in the relevant network test fixture or follow-up fixture.

## Verification

```bash
cd /Users/leoqin/Developer/Mavio/mavio_ios
swift test --package-path Packages/MavioNetwork --filter Upload
```
