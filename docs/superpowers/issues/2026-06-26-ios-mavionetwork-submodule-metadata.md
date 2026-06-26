Status: ready-for-agent

## Parent

Spec: `docs/superpowers/specs/2026-06-26-network-runtime-hardening-design.md`

## What to build

Add valid iOS root repository submodule metadata for `Packages/MavioNetwork` so standard Git submodule commands work from a fresh checkout.

## Acceptance criteria

- [ ] `.gitmodules` maps `Packages/MavioNetwork` to the existing MavioNetwork remote.
- [ ] `git submodule status --recursive` no longer fails because of a missing mapping.
- [ ] The existing gitlink target is not changed by this metadata-only fix.

## Blocked by

None - can start immediately.
