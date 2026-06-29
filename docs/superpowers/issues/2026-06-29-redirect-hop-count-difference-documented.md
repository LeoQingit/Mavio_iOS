# Redirect Hop Count Difference Documented

Status: complete

## Parent

Review: 2026-06-29 Claude fourth-round verification follow-up.

## Decision

User selected Option B: document the redirect hop-count difference and defer runtime alignment.

## Context

Both platforms enforce the same redirect safety predicates for automatic following: same-origin, plain `GET`, and no request body or upload body. The remaining difference is chain length:

- Android manually follows redirects and enforces an explicit five-hop cap.
- iOS relies on URLSession's platform redirect mechanism while applying the existing same-origin and replay-safe delegate guard; there is no explicit MavioNetwork hop cap today.

## Acceptance criteria

- [x] Android contract documentation states the explicit five-hop cap.
- [x] Cross-platform review documentation records the difference as confirmed and deferred by decision, not as an untriaged bug.
- [x] Missing-test checklist records the deferred multi-hop fixture gap and the condition for reopening it.
- [x] No production runtime behavior changes are made in this slice.

## Reopen when

- Product/runtime parity requires identical redirect-chain behavior across iOS and Android.
- A real endpoint depends on more than five same-origin redirects.
- Security review decides platform implicit redirect limits are not acceptable and iOS needs an explicit cap.

## Verification

```bash
git diff --check
```
