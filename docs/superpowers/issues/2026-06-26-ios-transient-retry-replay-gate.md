Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Align iOS transient transport retry semantics with Android by making `.retryTransientFailures` obey endpoint replay safety. Explicit transient retry should still retry replay-safe requests, but it must not retry endpoints whose replay policy forbids replay.

## Acceptance criteria

- [ ] Replay-safe POST/body with `.retryTransientFailures` still retries transient transport failures.
- [ ] `.never` replay policy with `.retryTransientFailures` does not retry.
- [ ] Automatic GET/plain retry behavior remains unchanged.
- [ ] Swift tests reflect the stricter retry contract.

## Blocked by

None - can start immediately.
