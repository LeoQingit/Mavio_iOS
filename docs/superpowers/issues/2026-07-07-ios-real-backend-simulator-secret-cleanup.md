Status: ready-for-agent

## What to build

Close the iOS real-backend simulator verification-code cleanup race by making the simulator-side secret path known and registered before the secret is written.

## Acceptance criteria

- [ ] Cleanup marker emission happens before simulator-side secret file write.
- [ ] Cleanup still removes the simulator-side file on normal exit.
- [ ] Validator coverage detects marker-after-write ordering.

## Blocked by

None - can start immediately.
