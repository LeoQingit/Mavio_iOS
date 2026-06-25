# Android Network Request Preparation And Security

Status: ready-for-agent

## What to build

Port request preparation, latest Mavio header injection, managed/retired/ambient header filtering, URL/path safety, external destination literal-host SSRF filtering, and structured logging redaction. This slice ensures every prepared request follows the current iOS security and observability boundary before real transport is introduced.

## Acceptance criteria

- [ ] Mavio requests inject the latest `X-App-*` header contract.
- [ ] Current Mavio managed headers and retired Mavio client headers are filtered from caller-provided Mavio headers.
- [ ] External requests filter ambient auth, cookie, forwarded, host, and cache headers while preserving allowed business headers such as API keys.
- [ ] Header name and value validation matches current iOS behavior.
- [ ] External destinations reject unsafe literal host forms covered by the iOS test matrix, including IPv4 numeric variants, special-use IPv6, NAT64, Teredo, 6to4, and unsafe embedded IPv4.
- [ ] Path traversal, encoded separator, double-encoding, and malformed percent-encoding cases are rejected.
- [ ] Structured logs do not expose bearer tokens, API key values, cookies, bodies, raw query strings, or raw full paths.
- [ ] Focused request preparation, external destination, path safety, and logging tests pass.

## Blocked by

- `docs/superpowers/issues/2026-06-25-android-network-core-models-mavio-sdk.md`
