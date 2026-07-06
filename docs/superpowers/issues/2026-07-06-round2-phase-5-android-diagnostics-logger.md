## What to build

Improve Android decoding failure diagnostics and app-level logger privacy without introducing raw body/header/token leakage.

## Acceptance criteria

- [ ] Android decode-failure network events include safe response metadata comparable to iOS.
- [ ] Decode-failure logs do not include raw body text, token-like sentinels, full URLs, header values, or unsafe exception debug text.
- [ ] Default app networking dependencies still use `NoopNetworkLogger`.
- [ ] Plain string sink logging is explicit and production-safe by construction.

## Blocked by

None - can start immediately.
