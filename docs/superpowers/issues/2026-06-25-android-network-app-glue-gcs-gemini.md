# Android Network App Glue GCS Gemini

Status: superseded-by-implemented-port

## What to build

Port the app-side network glue, placeholder session store, GCS upload range endpoint, Gemini upload endpoint factories, and upload URL validators. This slice should prove the Kotlin core framework supports the same product-facing endpoint patterns as the current iOS green host.

## Acceptance criteria

- [ ] App glue exposes a shared long-lived Mavio API client backed by the core network client.
- [ ] App auth coordinator stages refreshed sessions, commits only selected refresh results, caps staged sessions, and clears session on refresh failure.
- [ ] Tokens with unknown expiry are treated as nearly expired.
- [ ] Refresh client wiring avoids recursive force refresh and avoids a strong retain cycle.
- [ ] App device info provider maps Android-side app/platform values into the latest `X-App-*` contract.
- [ ] GCS check upload range endpoint matches current iOS headers, method, allowed host, status handling, and range parser behavior.
- [ ] Gemini direct init, forwarded init, and direct upload endpoints match current iOS headers, body models, allowed host checks, upload URL validation, and header decoder behavior.
- [ ] Focused app wiring, GCS, and Gemini tests pass.

## Blocked by

- `docs/superpowers/issues/2026-06-25-android-network-pipeline-auth-replay.md`

## Superseded

This was an initial Android port slice. Android app networking glue, auth coordination, GCS, Gemini, and upload timeout profile wiring have since been implemented and reviewed through later app-boundary, timeout, and strict-review issues. Retain this file as original slice history; verify against current Android app-networking source before reopening any specific gap.
