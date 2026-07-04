# Android Retained Response Body Public API Exposure

Status: blocked-needs-api-decision

## What to build

Decide whether Android `NetworkError` should publicly expose retained raw response body bytes, or whether retained bytes should become internal with a safer diagnostic summary.

## Acceptance criteria

- [ ] Public error API either redacts raw response bytes by design or documents caller responsibility clearly.
- [ ] iOS and Android have intentional parity or documented platform-specific API differences.
- [ ] Crash/logging guidance is updated if raw retained bytes remain public.

## Blocked by

Public API decision; changing this may break callers that inspect retained error bodies.

