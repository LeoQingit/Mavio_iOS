Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Align iOS transient transport retry semantics with Android by making `.retryTransientFailures` obey endpoint replay safety. Explicit transient retry should still retry replay-safe requests, but it must not retry endpoints whose replay policy forbids replay.

## Acceptance criteria

- [x] Replay-safe POST/body with `.retryTransientFailures` still retries transient transport failures.
- [x] `.never` replay policy with `.retryTransientFailures` does not retry.
- [x] Automatic GET/plain retry behavior remains unchanged.
- [x] Swift tests reflect the stricter retry contract.

## Completion notes

Implemented in the network runtime hardening work and re-verified during the runtime parity follow-up. The corresponding submodule commits and parent gitlinks are recorded in git history.

## Blocked by

None - can start immediately.
