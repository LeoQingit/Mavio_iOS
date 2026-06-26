Status: complete

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Add valid iOS root repository submodule metadata for `Packages/MavioNetwork` so standard Git submodule commands work from a fresh checkout.

## Acceptance criteria

- [x] `.gitmodules` maps `Packages/MavioNetwork` to the existing MavioNetwork remote.
- [x] `git submodule status --recursive` no longer fails because of a missing mapping.
- [x] The existing gitlink target is not changed by this metadata-only fix.

## Completion notes

Implemented in the network runtime hardening work and re-verified during the runtime parity follow-up. The corresponding submodule commits and parent gitlinks are recorded in git history.

## Blocked by

None - can start immediately.
