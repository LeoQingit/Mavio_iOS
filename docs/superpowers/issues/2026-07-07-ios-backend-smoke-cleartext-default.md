Status: ready-for-agent

## What to build

Make `Tools/MavioBackendSmoke` default to HTTPS and require explicit cleartext opt-in for HTTP real-backend URLs.

## Acceptance criteria

- [ ] Default backend smoke base URL is `https://testing.api.mavio.ai:9000`.
- [ ] Explicit HTTP base URL fails without `MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1`.
- [ ] Explicit HTTP base URL passes with `MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1`.

## Blocked by

None - can start immediately.
