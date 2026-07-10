Status: ready-for-agent

## What to build

Expand Android CI config validation so dependency lock/checksum artifacts cannot be modified or left untracked without failing the local gate.

## Acceptance criteria

- [ ] Modified root or submodule Gradle lockfiles fail validation.
- [ ] Modified root or submodule verification metadata fails validation.
- [ ] Modified wrapper properties or fixture checksum manifests fail validation.
- [ ] Current clean checkout passes validation.

## Blocked by

None - can start immediately.
