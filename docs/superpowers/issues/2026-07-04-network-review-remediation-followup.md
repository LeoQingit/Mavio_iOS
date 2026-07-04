# Network Review Remediation Follow-up

Status: ready-for-review

## What to build

Fix the actionable July 4 multi-agent findings around CI false-red behavior, iOS retry budget parity, automatic replay-safe retry parity, real-backend test cleanup, and stale Android bundled fixtures.

## Acceptance criteria

- [x] `network-unit` CI validation can run on a clean runner.
- [x] iOS retry attempts are bounded by remaining logical budget.
- [x] iOS and Android agree on `.automatic + .replaySafe` transient retry behavior.
- [x] Android bundled fixtures match shared fixture schema.
- [x] Real-backend test cleanup is safer under cancellation and runner-created resources are cleaned.
- [x] Deferred API/governance findings are tracked separately.

## Review follow-up fixes

- [x] iOS 401 reactive replay now obeys the remaining retry resource budget.
- [x] iOS upload retry tests assert the retry request timeout cap behavior.
- [x] Android bundled fixture mirror tests derive the fixture set from the shared root.
- [x] Android real-backend lifecycle treats assertion failures as cleanup-worthy test failures while still rethrowing JVM-fatal errors.
- [x] iOS upload-profile sessions preserve explicit parent credential storage.
- [x] Android decoding failures include a bounded diagnostic category in logs.
- [x] Android JSON decoding avoids a full intermediate `String` copy.

## Blocked by

None - implementation decision approved by maintainer.
