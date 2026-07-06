## What to build

Require explicit real-backend base URL configuration when `MAVIO_RELEASE_GATE=1`, while preserving local non-release fallback behavior.

## Acceptance criteria

- [ ] Cross-platform runner rejects release-gate mode with no explicit base URL.
- [ ] Ruby validator has a behavior probe for that rejection.
- [ ] Swift smoke config rejects release-gate mode with no explicit base URL.
- [ ] Android real-backend config rejects release-gate mode with no explicit base URL.
- [ ] Local non-release fallback remains available.

## Blocked by

None - can start immediately.

