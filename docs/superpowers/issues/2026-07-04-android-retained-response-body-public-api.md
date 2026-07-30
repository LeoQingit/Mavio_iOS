# Android Retained Response Body Public API Exposure

Status: complete

## What to build

Decide whether Android `NetworkError` should publicly expose retained raw response body bytes, or whether retained bytes should become internal with a safer diagnostic summary.

## Acceptance criteria

- [x] Public error API either redacts raw response bytes by design or documents caller responsibility clearly.
- [x] iOS and Android have intentional parity or documented platform-specific API differences.
- [x] Crash/logging guidance is updated if raw retained bytes remain public.

## Completion notes

- Resolved by keeping retained response metadata public while guarding against public raw `ByteArray` exposure in Android source-audit tests.
- Android contract documents bounded retained-body behavior and parity with iOS backend error mapping.

## Blocked by

None.
