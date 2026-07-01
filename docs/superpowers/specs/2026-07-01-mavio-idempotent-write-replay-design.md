# Mavio Idempotent Write Replay Design

## Decision

Backend Mavio write endpoints are idempotent for repeated calls. The mobile SDKs should trust that contract for every currently exposed Mavio non-GET endpoint factory and mark those endpoints as safe for replay and transient retry.

## Scope

Apply explicit replay and retry opt-ins to these endpoint factories on iOS and Android:

- `POST /sessions`
- `DELETE /sessions/current`
- `POST /sessions/current/refresh`
- `DELETE /sessions/{id}`
- `PATCH /users/me`
- `DELETE /users/me`
- `POST /users/me/invite/redeem`
- `PUT /users/me/email`
- `POST /users/me/email/bind`
- `PUT /users/me/password`
- `POST /users/password/reset`
- `POST /verifications`

GET endpoints keep their existing automatic replay behavior and do not need explicit overrides.

## Architecture

Do not change global retry defaults or low-level replay rules. The existing conservative defaults remain: automatic replay only covers plain GET, while mutable endpoints must opt in explicitly.

Each scoped endpoint factory should set:

- iOS: `replayPolicy: .replaySafe` and `transportRetryPolicy: .retryTransientFailures`
- Android: `replayPolicy = EndpointReplayPolicy.ReplaySafe` and `transportRetryPolicy = EndpointTransportRetryPolicy.RetryTransientFailures`

This reuses the existing pipeline gates for auth replay, transient transport retry, and HTTP 429/503 retry. No new retry counters, idempotency headers, or backend-specific special cases are introduced.

## Testing

Add contract tests on both platforms that enumerate the scoped non-GET factories and assert both replay policy and transport retry policy. The tests should fail before endpoint factory changes and pass after the explicit opt-ins are added.

Run targeted backend API tests first, then full network package tests for iOS and Android.
