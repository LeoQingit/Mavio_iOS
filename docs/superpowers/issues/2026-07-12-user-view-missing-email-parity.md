# Align missing nullable UserView email decoding

Status: complete

## What to build

Decode an omitted nullable `UserView.email` field as `null` on Android, matching iOS and preserving explicit string and explicit null behavior.

## Acceptance criteria

- [x] Missing, explicit-null, and present email cases decode consistently on both platforms.
- [x] The shared fixture or equivalent cross-platform contract records the behavior.
- [x] No unrelated DTO optionality changes are introduced.

## Blocked by

None - can start immediately.
