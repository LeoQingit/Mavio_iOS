Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-parity-followup-design.md`

Plan: `docs/superpowers/plans/2026-06-26-network-runtime-parity-followup.md`

## What to build

Align Android diagnostic response-body accounting with iOS. When a diagnostic-capped response returns early, Android should report the number of bytes actually read from the stream instead of raising the count to `Content-Length`.

## Acceptance criteria

- [ ] Diagnostic cap early return reports actual read bytes.
- [ ] Known `Content-Length` no longer inflates diagnostic `observedByteCount`.
- [ ] Terminal-enforced `Content-Length` preflight behavior remains unchanged.
- [ ] Android transport tests cover the new byte-count contract.

## Blocked by

None - can start immediately.
