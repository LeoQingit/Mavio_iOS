# X-App-Time Format Difference Documented

Status: complete

## Parent

Review: 2026-06-29 Claude fourth-round verification follow-up.

## Decision

User selected Option B: document the `X-App-Time` precision/format difference and defer runtime alignment.

## Context

Both platforms send the same managed Mavio metadata header name, `X-App-Time`, but the serialized value is not guaranteed to be byte-identical:

- iOS uses `Date().formatted(.iso8601)`.
- Android uses `Instant.now().toString()`, which may include fractional seconds depending on the instant precision.

This is acceptable only if consumers parse the value as an ISO-8601 instant. Consumers must not use raw string equality, fixed second precision, or byte-level signatures over this header without reopening this issue.

## Acceptance criteria

- [x] Android contract documentation records the format/precision difference.
- [x] Cross-platform review documentation records the difference as confirmed and deferred by decision, not as an untriaged bug.
- [x] No production runtime behavior changes are made in this slice.

## Reopen when

- Backend validation requires a fixed timestamp precision.
- Request signing, caching, or audit comparison depends on the raw `X-App-Time` string.
- Product/runtime parity requires byte-identical managed headers across iOS and Android.

## Verification

```bash
git diff --check
```
