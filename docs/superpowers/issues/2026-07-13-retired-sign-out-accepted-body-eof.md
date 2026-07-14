# Retired Sign-Out Drains Accepted Bodies To EOF

Status: needs-triage

## Decision

Recorded on 2026-07-13 and explicitly deferred from the current implementation batch.

## Finding

Both platforms treat 2xx and 401 retired-session sign-out responses as accepted, but still collect their response body to EOF. A slow or unbounded accepted body can retain the retired sign-out operation and transport resources unnecessarily.

## Future acceptance criteria

- Accepted 2xx/401 sign-out can finish without draining an irrelevant body to EOF.
- Response/connection cleanup remains correct on both platforms.
- Non-accepted status diagnostic-body behavior remains unchanged.
