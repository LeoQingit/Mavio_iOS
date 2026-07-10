Status: ready-for-agent

## What to build

Reconcile Android standalone network CI to the reviewed iOS fixture commit and fail validation when required canonical fixtures are missing.

## Acceptance criteria

- [ ] Android `.github/network-ci/ios-ref.txt` points at the reviewed iOS root commit.
- [ ] Android CI validation requires the fixture manifest.
- [ ] Android CI validation requires `auth-401-replay.json`.

## Blocked by

None - can start immediately.
