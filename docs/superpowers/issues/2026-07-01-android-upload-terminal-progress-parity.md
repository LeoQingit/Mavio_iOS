# Android Upload Terminal Progress Parity

Status: ready-for-agent
Label: ready-for-agent

## Parent

2026-07-01 multi-agent network runtime parity review.

## What to build

Make Android upload terminal progress match iOS endpoint-success semantics. Exact upload progress `1.0` must be emitted only after the upload endpoint send succeeds through acceptable status handling, response body limit enforcement, and response decoding.

## Acceptance criteria

- [ ] Android successful upload endpoint sends emit exact terminal progress `1.0`.
- [ ] Android upload decoder failures do not emit exact terminal progress `1.0`.
- [ ] Android transport upload progress no longer emits exact `1.0` before pipeline success.
- [ ] Existing Android upload cancellation, response failure, redirect, and write failure progress guarantees remain covered.
- [ ] iOS behavior is not changed.
- [ ] Focused Android progress tests and full `:mavio-network:test` pass.

## Design

`docs/superpowers/specs/2026-07-01-android-upload-terminal-progress-parity-design.md`

## Blocked by

None - can start immediately.
